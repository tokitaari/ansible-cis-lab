# 6.04 - OpenSCAP: vier Hosts scannen und die Ergebnisse beurteilen

*[English](README.md)*

| Stufe | Schwierigkeit | Zeit | CIS-Bezug | Hosts |
|---|---|---|---|---|
| Stufe 6 - Über den Benchmark hinaus | ★★★★☆ | ~75 Min. | - (-) | `debian:ubuntu:fedora:rocky` |

**Konzepte:** `OpenSCAP`, `SCAP data stream`, `XCCDF results`, `exit codes`, `applicability`

## Ziel

Scanne vier Hosts mit OpenSCAP und dem CIS-Profil Level 1 Server, hol die Ergebnisse auf den Control-Node und schreib eine Zusammenfassung, die "nichts schlug fehl" nicht mit "nichts wurde geprüft" verwechselt.

## Hintergrund

Deine 5.01-Rolle beurteilt ihre eigene Arbeit. Ein unabhängiger Scanner mit fremden Regeln ist die
Gegenprobe: `oscap` wertet einen *Data Stream* aus - hier die Inhalte von ComplianceAsCode, dem
Projekt hinter dem SCAP Security Guide - und meldet je Regel ein Ergebnis. Lektion L21 erklärt die
Bestandteile, die Ergebniszustände und die Exit-Codes; lies sie zuerst.

Woher Scanner und Inhalte kommen, ist je Host verschieden:

| Host | Scanner-Paket | Data Stream | Profil |
|---|---|---|---|
| debian | `openscap-scanner` | `/opt/cac/ds/ssg-debian13-ds.xml` im Control-Node, kopiere ihn auf den Host | `cis_level1_server` |
| ubuntu | `openscap-scanner` | `/opt/cac/ds/ssg-ubuntu2604-ds.xml` im Control-Node, kopiere ihn auf den Host | `cis_level1_server` |
| fedora | `openscap-scanner` | Paket `scap-security-guide`: `/usr/share/xml/scap/ssg/content/ssg-fedora-ds.xml` | `cis_server_l1` |
| rocky | `openscap-scanner` | Paket `scap-security-guide`: `/usr/share/xml/scap/ssg/content/ssg-rl10-ds.xml` | `cis_server_l1` |

Die vollständige Profil-ID ist `xccdf_org.ssgproject.content_profile_` plus der Name aus der
Tabelle. Rocky fällt aus der Reihe: Sieh genau hin, was der Scan dort meldet.

`summary.json` hat einen Schlüssel je Host:

| Schlüssel | Wert |
|---|---|
| `profile` | die vollständige ID des Profils |
| `counts` | die Zahl der Ergebnisse je Zustand, z. B. `{"pass": 120, "fail": 9, "notapplicable": 250}`, ohne `notselected` |
| `evaluated` | die Summe aus `pass`, `fail`, `error` und `unknown` |
| `verdict` | `no-result`, wenn `evaluated` 0 ist, `pass`, wenn jede ausgewertete Regel bestanden ist, sonst `fail` |

## Anforderungen

- [ ] `/lab/work/6.04/site.yml` installiert auf den vier Hosts, was die Tabelle nennt, und scannt jeden als root. Was je Host verschieden ist, steht in Daten, nicht in kopierten Tasks.
- [ ] Das Play nimmt das Profil aus der Variable `scan_profile`, sodass `-e scan_profile=...` es überschreibt. Ein Scan, der nicht laufen konnte, lässt das Play scheitern; ein Scan, der nicht bestandene Regeln fand, nicht.
- [ ] Jeder Lauf holt `/lab/work/6.04/reports/<host>-results.xml` (die XCCDF-Ergebnisse) und `/lab/work/6.04/reports/<host>.html` (den Bericht).
- [ ] `/lab/work/6.04/summary.json` folgt für alle vier Hosts der Tabelle oben.
- [ ] Ein zweiter Lauf meldet `changed=0`, und auf den Hosts kann nur root die Ergebnisse lesen: Sie listen die Schwachstellen des Systems auf.
- [ ] `lab check 6.04` ist erfolgreich.

## Vorgehen

```bash
lab start 6.04            # legt /lab/work/6.04/ an
cd /lab/work/6.04
oscap info --profiles /opt/cac/ds/ssg-debian13-ds.xml   # oscap gibt es auch im Control-Node
vim site.yml
ansible-playbook site.yml --limit debian                # zuerst ein Host
ansible-playbook site.yml
lab check 6.04            # führt dein site.yml aus, vergleicht summary.json mit den Ergebnissen (~2 Min.)
```

Der Control-Node braucht `/opt/cac` (`ls /opt/cac/ds`). Fehlt es, ist dein Image älter als diese
Übung: Führe auf dem Host `./lab.sh up` aus, das baut das Image neu.

Hängst du fest? `lab hint 6.04 1` (sanft) ... `lab hint 6.04 3` (fast die Lösung).  
Bestanden? Lies `lab explain 6.04` - dort stehen Stolperfallen und Praxis-Hinweise.
Die Übung installiert den Scanner und ändert keine Einstellung; `./lab.sh reset <host>` entfernt ihn wieder.

## Bonus (optional)

- Öffne `reports/debian.html` im Browser und nimm eine nicht bestandene Regel: Welche Datei hat die Prüfung gelesen, und welche Korrektur schlägt der Bericht vor?
- Löse 1.02 und 3.05 (`lab solve`) auf frischen Targets, scanne erneut und vergleiche die beiden Zusammenfassungen. Welche Regeln haben sich geändert, und welche deiner Controls sieht das Profil gar nicht?
- Scanne auch alma. Finde mit `oscap info` heraus, für welche Plattform der Data Stream aus dem Paket gemacht ist, und vergleiche das mit `/etc/os-release`.
- Nimm den SCAP-Score (`<score>` in den Ergebnissen) in die Zusammenfassung auf. Warum ist er 0 auf einem Host, auf dem nichts ausgewertet wurde, und was würde ein Dashboard daraus machen?
