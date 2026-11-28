# 6.02 - Eigene Plugins: ein Filter und ein Callback für den Compliance-Report

*[English](README.md)*

| Stufe | Schwierigkeit | Zeit | CIS-Bezug | Hosts |
|---|---|---|---|---|
| Stufe 6 - Über den Benchmark hinaus | ★★★★☆ | ~90 Min. | - (-) | `targets` |

**Konzepte:** `filter plugin`, `callback plugin`, `set_stats`, `plugin options`, `plugin search path`

## Ziel

Schreibe zwei Filter-Plugins, die die Befunde eines Audits zählen und einen Score berechnen, und ein Callback-Plugin, das den Compliance-Report am Ende des Laufs schreibt - für jeden Host, auch für einen, der gescheitert oder nicht erreichbar war.

## Hintergrund

Der Report der 5.01-Rolle zählt seine Befunde mit einer Jinja-Schleife über einen `namespace`,
und ein Task schreibt ihn. Niemand kann die Schleife testen, und ein Host, der vor diesem Task
scheitert, fehlt im Report - der dann besser aussieht, als die Flotte ist. Diese Übung verlegt das
Zählen in ein Filter-Plugin und den Report in ein Callback-Plugin. Lektion L19 erklärt beides;
lies sie zuerst.

Die Befunde kommen von der kleinen Rolle `cis_probe` in `/lab/ansible/roles/cis_probe`. Sie liest
nur (`stat`, `slurp`) und setzt `cis_probe_findings`: eine Liste von Befunden wie die von 5.01 -
`id`, `level`, `title`, `status`, `reason` - für sieben Kontrollen. Sie ändert nichts auf den
Targets, und du änderst sie nicht. `lab start 6.02` kopiert ein `site.yml`, das sie anwendet und
noch mit der Jinja-Schleife zählt.

Die Filter und der Report folgen diesem Vertrag:

| | Was | Regel |
|---|---|---|
| R1 | `cis_counts(findings)` | ein Dict mit allen sechs Status als Schlüsseln - `pass`, `fixed`, `fail`, `excepted`, `out-of-profile`, `not-applicable` - und der Anzahl der Befunde mit jedem, 0 eingeschlossen. Ein Befund mit einem anderen Status: `AnsibleFilterError`, dessen Meldung diesen Status nennt |
| R2 | `cis_score(findings)` | (pass + fixed) × 100 / (pass + fixed + fail), abgerundet auf eine ganze Zahl; `None`, wenn pass + fixed + fail 0 ist. Ein unbekannter Status: derselbe Fehler wie bei R1 |
| R3 | der Report | ein JSON-Objekt mit einem Schlüssel je Host des Laufs: `{"status": "ok", "counts": ..., "score": ...}` aus den `cis_compliance`-Daten des Hosts, `{"status": "failed"}` für einen Host mit einem gescheiterten Task, `{"status": "unreachable"}` für einen, der nicht erreichbar war, `{"status": "no-data"}` für jeden anderen Host ohne Daten |
| R4 | die Zusammenfassung | nach dem Recap eine Zeile je Host, die mit dem Hostnamen beginnt; für einen Host mit Daten enthält sie das Wort `score` und den Score |

## Anforderungen

- [ ] `/lab/work/6.02/filter_plugins/` enthält eine Python-Datei mit einer Klasse `FilterModule`, die `cis_counts` (R1) und `cis_score` (R2) bereitstellt. Sie funktionieren, wenn sie aus Python aufgerufen werden und in einem Play.
- [ ] `site.yml` verwendet beide Filter statt der Jinja-Schleife und übergibt das Ergebnis an den Callback: `ansible.builtin.set_stats` je Host mit dem Schlüssel `cis_compliance` und darunter den Schlüsseln `counts` und `score`.
- [ ] `/lab/work/6.02/callback_plugins/cis_report.py` ist ein `aggregate`-Callback namens `cis_report`, der nur läuft, wenn er aktiviert ist. Sein `DOCUMENTATION` erklärt die Option `report_path`: Umgebungsvariable `CIS_REPORT_PATH`, Default `cis-report.json`.
- [ ] Am Ende eines Laufs schreibt der Callback den Report (R3) nach `report_path` und gibt die Zusammenfassung (R4) aus - für jeden Host des Laufs, auch einen gescheiterten und einen unerreichbaren.
- [ ] `lab check 6.02` besteht: Er ruft deine Filter mit eigenen Fällen auf, führt dein `site.yml` mit dem Callback aus und führt `cis_probe` mit deinen Plugins noch einmal aus, mit einem unerreichbaren Host `ghost` und einem scheiternden alpine.

## Vorgehen

```bash
lab start 6.02            # legt /lab/work/6.02/ mit site.yml an; die Rolle liegt in /lab/ansible/roles/cis_probe
cd /lab/work/6.02
mkdir -p filter_plugins callback_plugins
ansible-playbook site.yml                                        # der Starter: in Jinja gezählt
# filter_plugins/<name>.py und callback_plugins/cis_report.py schreiben, site.yml ändern, dann:
ANSIBLE_CALLBACKS_ENABLED=cis_report ansible-playbook site.yml   # mit deinem Callback
cat cis-report.json
lab check 6.02            # Filter-Fälle, dein site.yml, ein Lauf mit einem gescheiterten und einem unerreichbaren Host (~1 Min.)
```

Wegen `ANSIBLE_CONFIG` des Labs ignoriert Ansible eine `ansible.cfg` in `/lab/work/6.02`:
Aktiviere den Callback mit der Umgebungsvariablen. Auf frischen Targets scheitert jede Kontrolle
der Probe - ein Score von 0 auf allen acht Hosts ist dort die richtige Antwort.

Festgefahren? `lab hint 6.02 1` (sanft) ... `lab hint 6.02 3` (fast die Lösung).  
Bestanden? Lies `lab explain 6.02` - dort stehen Stolperfallen und Praxis-Hinweise.
Die Übung liest die Targets nur; es gibt nichts zurückzusetzen.

## Bonus (optional)

- Dokumentiere `cis_counts` mit einer Datei `filter_plugins/cis_counts.yml` (Schlüssel `DOCUMENTATION`, `EXAMPLES`, `RETURN`) und lies sie mit `ansible-doc -t filter -M filter_plugins cis_counts`.
- Schreibe pytest-Tests für beide Filter in `tests/test_filters.py` (pytest ist seit 6.01 im Control-Node): keine Befunde, jeder Status einmal, das Runden, ein unbekannter Status (`pytest.raises`).
- Führe `lab solve 2.01` aus und dann noch einmal dein `site.yml`: Welche Zahlen ändern sich, und auf welchen Hosts?
- Verwende die Filter in deiner 5.01-Rolle: Lege die Filter-Datei nach `/lab/work/roles/cis/filter_plugins/`, ersetze die Jinja-Schleife in `tasks/report.yml` durch `cis_findings | cis_counts`, übergib die Zahlen mit `set_stats` und aktiviere `cis_report` für einen Lauf von 5.01.
- Verlege beide Plugins in eine Collection `lab.cis` (`/lab/work/6.02/collections/ansible_collections/lab/cis/plugins/filter/` und `.../callback/`, dazu eine `galaxy.yml`). Das Playbook ruft dann `lab.cis.cis_counts` auf, und der Callback wird als `lab.cis.cis_report` aktiviert - was sagt Ansible, wenn du ihn als `cis_report` aktivierst?
