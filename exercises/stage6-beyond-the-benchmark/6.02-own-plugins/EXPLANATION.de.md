# 6.02 - Eigene Plugins: ein Filter und ein Callback für den Compliance-Report: Erklärung

### Was der Check prüft
`lab check 6.02` führt `check.sh` aus; es liest die Targets nur. Danach führt `lab` dein
`site.yml` noch einmal mit `--check` aus und erwartet `changed=0` (`idempotency: true`).

1. **Dateien:** `site.yml` verwendet `cis_counts` und `cis_score`, `filter_plugins/` existiert,
   `callback_plugins/cis_report.py` existiert.
2. **Die Filter aus Python:** Jede `.py`-Datei in `filter_plugins/` wird importiert, und die
   Klassen `FilterModule` müssen beide Filter bereitstellen. Sechs Fälle mit den erwarteten Zahlen
   und Scores: keine Befunde (Score `None`), jeder Status einmal (66), 1 pass und 2 fail (33),
   2 pass und 1 fail (66 - `round()` ergäbe 67), nur Status, die nicht bewertet werden (`None`),
   1 fixed und 3 fail (25). Der Score muss ein `int` sein (oder `None`), kein Float. Ein Befund mit
   dem Status `passed` muss in beiden Filtern `AnsibleFilterError` auslösen, mit `passed` in der
   Meldung.
3. **Die Filter in einem Play:** Ein Playbook baut die Befunde mit `community.general.dict_kv` und
   prüft Zahlen und Score mit `assert` - dort bekommt der Filter die Lazy-Container von Ansible.
4. **Die Dokumentation:** `ansible-doc -j -t callback -M callback_plugins cis_report` muss sie
   lesen können: Typ `aggregate` (oder `notification`), Option `report_path` mit der
   Umgebungsvariablen `CIS_REPORT_PATH` und dem Default `cis-report.json`.
5. **Dein `site.yml`** mit `ANSIBLE_CALLBACKS_ENABLED=cis_report`: Exit-Code 0, keine Warnung
   `Callback dispatch ... failed`, ein Report-Eintrag `ok` für jedes der acht Targets, dessen
   Zahlen zusammen 7 ergeben (die Kontrollen der Probe), und für jedes nach dem Recap eine
   Zusammenfassungszeile mit `score`.
6. **Ein Lauf mit einem gescheiterten und einem unerreichbaren Host:** Das eigene Playbook des
   Checks wendet `cis_probe` an (Level 2, eine andere Ausnahme), übergibt Zahlen und Score mit
   deinen Filtern und `set_stats` und behält die Befunde jedes Hosts für sich. Ein zweites
   Inventar fügt `ghost` hinzu (127.0.0.1, Port 1) und gibt alpine ein ungültiges Level, sodass
   dort der erste Task der Rolle scheitert. Der Report muss dann genau so aussehen: `unreachable`
   für ghost, `failed` für alpine, und für die anderen sieben die Zahlen und der Score, die der
   Check aus denselben Befunden berechnet.
7. **Aktivierung und der Default-Pfad:** nur auf debian, einmal ohne `ANSIBLE_CALLBACKS_ENABLED`
   (es darf keine Datei entstehen) und einmal mit, aber ohne `CIS_REPORT_PATH` (`cis-report.json`
   muss im aktuellen Verzeichnis entstehen).

Nicht geprüft: ob der Report `level` und `title` behält (er braucht sie nicht), die
Zusammenfassungszeilen gescheiterter und unerreichbarer Hosts, die `ini`-Einstellung der Option,
`aggregate` in deinem `set_stats`-Task. Gemessen mit der Musterlösung auf allen acht Targets: der
Check 42 s, `tools/run-solutions.sh 6.02` 136 s (mit Reset, 0.02 und dem zweiten Lauf).

### So funktioniert es

#### Eine Funktion, zwei Aufrufer
Ein Filter ist eine einfache Funktion, also ruft der Check ihn zweimal auf. Aus Python bekommt er
echte `list`s und `dict`s, und ein falscher Fall zeigt sich als `cis_score(2 pass, 1 fail) = 67,
expected 66`. Aus einem Play bekommt er `_AnsibleLazyTemplateList` und `_AnsibleLazyTemplateDict`
(ansible-core ab 2.19): Sie sind von `list` und `dict` abgeleitet, also funktionieren
`isinstance()`, `for`, `.get()` und `len()`, `type(x) is list` nicht. Gemessen: Ein Mutant, der
`type(findings) is not list` prüfte, bestand jeden Python-Fall und scheiterte in Schritt 3. Eine
Ausnahme in einem Filter erreicht dich als `The filter plugin 'cis_counts' failed: <message>`,
gleich welcher Klasse; der Check besteht auf `AnsibleFilterError`, weil Ansibles eigene Filter
diesen Fehler werfen und ein Aufrufer ihn abfangen kann.

#### Was der Callback am Ende sieht
`v2_playbook_on_stats(stats)` läuft einmal, nach dem Recap. `stats.processed` nennt jeden Host,
den der Lauf berührt hat - ghost eingeschlossen, obwohl dort nie ein Modul lief. `stats.dark`
enthält die unerreichbaren Hosts, `stats.failures` die mit einem gescheiterten Task.
`stats.custom` enthält, was `set_stats` übergeben hat, mit `per_host: true` unter dem Namen des
Hosts. alpine scheitert am ersten Task der Rolle (`assert` auf das Level), erreicht `set_stats`
also nie und hat keinen Eintrag; ghost auch nicht. Ein Callback, der über `stats.custom` statt über
`stats.processed` geht, lässt beide weg - gemessen mit einem Mutanten: `ghost: missing in the
report`, `alpine: missing in the report`. Und einer, der zwar über `stats.processed` geht, aber nur
in `stats.custom` nachsieht, meldet beide als `no-data`, und das verschweigt den Grund. Die Werte
in `stats.custom` sind Ansibles markierte Typen (`_AnsibleTaggedDict`, `_AnsibleTaggedInt`);
`json.dump` schreibt sie wie ihre einfachen Typen, `None` als `null`.

#### Aktivierung, Optionen und Fehler, die nicht scheitern lassen
`CALLBACK_NEEDS_ENABLED = True` hält den Callback still, bis `ANSIBLE_CALLBACKS_ENABLED` ihn nennt.
Schritt 7 des Checks läuft einmal mit *nicht gesetzter* Variable: Gemessen mit ansible-core 2.21
bringt ein leeres `ANSIBLE_CALLBACKS_ENABLED=` sogar einen Callback mit `NEEDS_ENABLED = False` zum
Schweigen, also zeigt nur eine nicht gesetzte Variable den Unterschied. Eine `ansible.cfg` in
`/lab/work/6.02` hilft nicht: Der Control-Node setzt `ANSIBLE_CONFIG`, und Ansible liest nur diese
eine Datei.
Die Option gibt es nur über `DOCUMENTATION`: `get_option("report_path")` nimmt die
Umgebungsvariable, dann einen `ini`-Eintrag, dann den Default. Ohne den String wirft
`get_option()` `KeyError('report_path')`. Jede Ausnahme in einem Callback wird zu `[WARNING]:
Callback dispatch 'v2_playbook_on_stats' failed for plugin 'cis_report': ...`, und der Lauf endet
trotzdem mit 0 - darum sucht Schritt 5 die Ausgabe nach dieser Zeile ab, und die Schritte 6 und 7
sehen nach der Datei selbst. Die Musterlösung legt außerdem das Verzeichnis von `report_path` an,
wenn es fehlt: `lab solve 6.02` schreibt nach `/lab/work/6.02/`, bevor `lab start 6.02` es angelegt
hat.

#### Ein Score, der nur zählt, was bewertet wurde
`excepted`, `out-of-profile` und `not-applicable` sind keine Ergebnisse einer Prüfung auf dem Host,
also lässt der Score sie weg: (pass + fixed) von (pass + fixed + fail). Wurde nichts bewertet, gibt
es keinen Score - `None`, nicht 0 und nicht 100, die beide ein Ergebnis behaupten würden. Das
Abrunden hält einen Host mit einer scheiternden Kontrolle unter 100, gleich wie viele Kontrollen es
gibt.

### Hinweise je Familie

Frische Targets nach 0.02, so wie `cis_probe` sie sieht (gemessen):

| os_family | Hosts | Was die Probe vorfindet |
|---|---|---|
| Debian | debian, ubuntu | `passwd`/`group` 0664, `shadow` und `gshadow` root:shadow 0644, Banner mit `\`-Escapes, kein `auditctl` |
| RedHat | rocky, alma, fedora | wie Debian, aber `shadow` und `gshadow` root:root 0644; die Banner von fedora sind symbolische Links (`slurp` folgt ihnen) |
| Suse | opensuse | kein `/etc/gshadow` (`not-applicable`), `shadow` root:shadow 0644 |
| Alpine | alpine | kein `/etc/gshadow`, `shadow` root:shadow 0644 |
| Archlinux | arch | `auditctl` installiert - der einzige Host, auf dem `6.3-auditctl` auf Level 2 besteht (Level 1: out of profile) |

Level 1 mit der Ausnahme des Starters: Score überall 0, 5 fail (4 und ein `not-applicable` auf
opensuse und alpine), 1 excepted, 1 out of profile. Der Level-2-Lauf des Checks ohne diese Ausnahme
ergibt für arch 16 (1 von 6), für die anderen 0.

### Stolperfallen und gemessene Fakten

| Symptom | Ursache | Abhilfe |
|---|---|---|
| `cis_score(2 pass, 1 fail) = 67, expected 66` | `round()` | `(pass + fixed) * 100 // assessed` |
| `cis_score(...) = 66.66666666666667` | `/` liefert einen Float | `//` |
| `cis_counts(no findings) = {}` | nur vorkommende Status werden gezählt | mit allen sechs Schlüsseln und 0 anfangen |
| `cis_score(no findings) = 0, expected None` | 0 behauptet ein Ergebnis | `None`, wenn nichts bewertet wurde |
| Die Python-Fälle bestehen, das Play scheitert | `type(x) is list` auf einem Lazy-Container | `isinstance()` |
| `raises ValueError ... not AnsibleFilterError` | eine andere Ausnahmeklasse | `from ansible.errors import AnsibleFilterError` |
| ghost und alpine `missing in the report` | der Callback geht über `stats.custom` | über `stats.processed` gehen |
| ghost und alpine `no-data` | `stats.dark` und `stats.failures` nicht angesehen | sie zuerst prüfen |
| `the callback wrote cis-report.json without being enabled` | `CALLBACK_NEEDS_ENABLED = False` (oder fehlt) | `True` |
| `[WARNING]: Callback dispatch ... failed`, Exit-Code 0 | eine Ausnahme im Callback | die Meldung lesen; der Lauf scheitert nicht für dich |
| `ansible-doc ... Missing documentation` | kein `DOCUMENTATION`-String | ergänzen; `get_option()` braucht ihn auch |
| site.yml: jeder Host `no-data` | kein `set_stats`, `per_host: false` oder ein anderer Schlüssel | `per_host: true`, Schlüssel `cis_compliance` |
| `Skipping callback plugin 'cis_report', unable to load` | der Callback liegt in einer Collection | ihn über seinen FQCN aktivieren, z. B. `lab.cis.cis_report` |

### Praxis-Hinweise
- Plugins, die mehr als ein Projekt verwendet, gehören in eine Collection, mit `ansible-test
  sanity` und Unit-Tests in der CI. Ein Filter ist das am leichtesten testbare Plugin: kein Host,
  keine Verbindung.
- Für die CI bringt ansible-core einen Callback mit, der JUnit-XML schreibt
  (`ansible.builtin.junit`); für Zeiten `ansible.posix.profile_tasks`. Lies sie, bevor du einen
  eigenen schreibst.
- Ein Report, den eine Pipeline hochlädt, braucht eine Absicherung: die alte Datei vor dem Lauf
  entfernen, danach prüfen, dass eine neue existiert, und die Warnung `Callback dispatch` als
  Fehler behandeln.
- Auf AWX oder der Ansible Automation Platform läuft das Playbook in einem Execution Environment:
  Ein Callback muss im Image oder neben dem Playbook liegen, und der eigene Callback der Plattform
  bleibt der `stdout`-Callback.
- Ein Score ist eine Zusammenfassung für Menschen, nicht das Audit: Bewahre die Befunde daneben
  auf, mit den Kontrollen, die ausgenommen wurden, und warum.

### Weiterführend
- Lektion [L19 - Eigene Plugins](../../../docs/lessons/L19-own-plugins.de.md): Plugin-Typen und Pfade, Filter, Lazy-Container, Callbacks, Optionen, `set_stats` - die Konzepte vor dieser Übung.
- Lektion [L10 - Compliance-Reporting](../../../docs/lessons/L10-compliance-reporting.de.md): Befunde als Daten, die Status, der Report von 5.01.
- Übung [5.01 - Abschlussprojekt: CIS-Rolle mit Audit- und Enforce-Modus](../../stage5-capstone/5.01-capstone-cis-role/README.de.md): die Jinja-Schleife, die diese Übung ersetzt.
- [Ansible: developing plugins](https://docs.ansible.com/projects/ansible/latest/dev_guide/developing_plugins.html) - Filter- und Callback-Plugins, `DOCUMENTATION`, `get_option()`.
- [`ansible.builtin.set_stats`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/set_stats_module.html) - `per_host`, `aggregate`.

## Musterlösung

Zeige sie mit `lab solution 6.02`, wende sie mit `lab solve 6.02` an (es führt `site.yml` mit
aktiviertem Callback aus, schreibt `/lab/work/6.02/cis-report.json` und ändert nichts auf den
Targets).
