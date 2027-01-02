# 6.04 - OpenSCAP: vier Hosts scannen und die Ergebnisse beurteilen: Erklärung

### Was der Check prüft
`lab check 6.04` führt `check.sh` aus; danach lässt `lab` dein `site.yml` noch einmal mit `--check`
laufen und erwartet `changed=0` (`idempotency: true`).

1. **Ein Scan, der nicht laufen kann:** `site.yml --limit debian -e scan_profile=no_such_profile`
   muss scheitern. `oscap` endet dort mit Exit-Code 1.
2. **Dein `site.yml`** muss auf allen vier Hosts durchlaufen, obwohl Regeln nicht bestanden sind.
3. **Die Dateien:** `reports/<host>-results.xml` und `reports/<host>.html` sind da und stammen aus
   diesem Lauf; die Ergebnisse enthalten ein `TestResult` des Profils aus der README. Auf debian,
   ubuntu und fedora muss der Benchmark der des Hosts sein, vertauschte Data Streams fallen also auf.
4. **Die Zusammenfassung:** Der Check zählt die `rule-result`-Elemente der geholten Ergebnisse
   selbst und vergleicht `profile`, `counts`, `evaluated` und `verdict` je Host. Im Check steht keine
   erwartete Zahl, neuere Inhalte oder ein gehärteter Host stören ihn also nicht.

Nicht geprüft: die Dateirechte auf den Hosts und ob die Unterschiede der Hosts in Daten stehen.

### So funktioniert es

#### Drei Exit-Codes
`oscap xccdf eval` endet mit 0, wenn keine Regel mit `fail`, `error` oder `unknown` endete, mit 2,
wenn mindestens eine das tat, und mit 1, wenn der Scan nicht laufen konnte: unbekanntes Profil,
unlesbarer Data Stream. 2 kann also auch heißen, dass ein Test gescheitert ist; nur die Anzahlen
zeigen es. `command` nennt alles außer 0 einen Fehler, das Play hält also am ersten Host mit einer 2
an. Der umgekehrte Fehler ist schlimmer: `failed_when: false` verschluckt auch die 1, und auf
dem Host liegen dann die Ergebnisse des letzten Scans, der funktioniert hat.
`failed_when: scan_run.rc not in [0, 2]` trennt die beiden Fälle.

#### Grün und leer: rocky
Rocky endet mit Exit-Code 0 und `notapplicable` für jede Regel. Nichts schlug fehl, weil nichts
geprüft wurde. Ein Data Stream nennt die Betriebssysteme, für die er geschrieben ist (die
`platform`-Elemente des Benchmarks), und `oscap` wertet keine Regel aus, wenn keines davon zum Host
passt.

Dass das allein genügt, ist mit den RHEL-10-Inhalten des Projekts in einfachen Containern von Rocky
10 und Alma 10 gemessen: alle 325 Regeln `notapplicable`. Ohne die eine `platform`-Zeile des
Benchmarks wurden mit einer Kopie in denselben Containern auf Rocky 81 und auf Alma 76 Regeln
ausgewertet. `ssg-rl10-ds.xml` aus dem Paket (0.1.82) zeigt auf dem rocky-Target dasselbe Bild; dort
ist die Ursache nicht nachverfolgt. Ändere die Plattformzeile nicht in Produktion: Du würdest die
eine Prüfung abschalten, ob die Inhalte zum Host passen. Nimm Inhalte, die für die Distribution
gemacht sind.

Für diesen Fall gibt es das Urteil `no-result`. Eine Pipeline, die nur den Exit-Code ansieht oder
die nicht bestandenen Regeln zählt, meldet rocky als besten Host der Flotte.

#### Warum auf den anderen drei die meisten Regeln `notapplicable` sind
Regeln und Gruppen von Regeln tragen eigene Plattformbedingungen. Im Profil für Debian 13 brauchen
228 von 427 Regeln ein installiertes Kernel-Paket (`linux-base` auf Debian und Ubuntu, `kernel-core`
auf Fedora), 7 eine echte Maschine (kein `/.dockerenv`), andere ein Paket wie `gdm3`. Die Container
haben kein Kernel-Paket, also fällt jede SSH-, sysctl- und Audit-Regel weg. Übrig bleiben
Dateirechte, Konten und Pakete. Auf einer VM wertet dasselbe Play weit mehr aus.

#### Zwei Wege zu den Inhalten
Fedora und Rocky liefern die Inhalte als `scap-security-guide`; das Paket wird mit dem System
aktualisiert, und die Version bestimmst nicht du. Für Debian 13 und Ubuntu 26.04 baut das Lab sie im
Control-Node aus einem festgelegten Commit (`/opt/cac/REVISION`), und das Play verteilt sie. Dann
bekommt jeder Host denselben Stand, und du bist es, der ihn aktualisieren muss. Lektion L22 zeigt,
wie sie gebaut werden.

### Hinweise je Familie

| os_family | Hosts | Was der Scan vorfindet |
|---|---|---|
| Debian | debian, ubuntu | kein Paketindex im Image; Inhalte aus dem Control-Node; Profil `cis_level1_server`. Das Profil für Ubuntu 26.04 ist noch als Entwurf gekennzeichnet |
| RedHat | fedora | Inhalte aus dem Paket; das Profil heißt `cis_server_l1` und ist als Entwurf gekennzeichnet |
| RedHat | rocky | Inhalte aus dem Paket, keine Regel ausgewertet |

Gemessen in Containern (einfache Distributions-Images für debian, fedora und rocky, das Lab-Image
für ubuntu): debian 160 von 427 Regeln ausgewertet, 5 nicht bestanden; ubuntu 169 von 442, 25 nicht
bestanden; fedora 83 von 324, 8 nicht bestanden; rocky 0 von 324. Deine Zahlen hängen vom Zustand
der Targets ab.

### Stolperfallen und gemessene Fakten

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Das Play scheitert am ersten Host mit Exit-Code 2 | `command` akzeptiert nur 0 | `failed_when: scan_run.rc not in [0, 2]` |
| `counts` ist `{"Result": 427}` oder leer | `stdout_lines` trennt am Wagenrücklauf, den `oscap` nach `Result` schreibt | `stdout` mit `^Result\s+(\w+)` und `multiline=True` durchsuchen |
| `No package matching 'openscap-scanner' is available` auf ubuntu | das Image hat keinen Paketindex, und sein Verzeichnis sieht für `cache_valid_time` frisch aus | zuerst nach den Indexdateien sehen, wie in 3.03 |
| `No profile matching suffix "..." was found`, Exit-Code 1 | das Profil heißt in diesem Data Stream anders | `oscap info --profiles <data stream>` |
| Ein zweiter Lauf meldet `changed` | `fetch` sieht jedes Mal neue Zeitstempel in den Ergebnissen | `changed_when: false` |
| `WARNING: Datastream component ... points out to the remote` | der Data Stream verweist auf einen Schwachstellen-Feed, der nicht geladen wird | hier harmlos; `--fetch-remote-resources` würde ihn laden |
| rocky ist der einzige Host mit dem Urteil `pass` | 0 nicht bestanden von 0 ausgewertet | `no-result`, wenn nichts ausgewertet wurde |

### Praxis-Hinweise
- Gib die Zahl der ausgewerteten Regeln immer neben den nicht bestandenen an. An ihr siehst du, dass
  eine Plattform, ein Paket oder ein neues Release still Regeln weggenommen hat.
- Ergebnisse und Berichte beschreiben, wie man den Host angreift. Halte sie nur für root lesbar, hol
  sie über die vorhandene Verbindung, und lege fest, wie lange du sie aufbewahrst.
- Ein Scan ist billig, aber nicht umsonst: Manche Regeln durchsuchen das ganze Dateisystem. Scanne in
  Wellen (L14) und nicht auf jedem Host in derselben Minute.
- Nenne die Version der Inhalte im Bericht. Wechselt eine Regel von `pass` auf `fail`, hat sich der
  Host geändert oder die Regel.
- Das Profil ist die Auslegung des Benchmarks durch das Projekt ComplianceAsCode. Ein Prüfer, der
  Ergebnisse von CIS-CAT verlangt, meint genau diese.

### Weiterführend
- Lektion [L21 - Scannen mit OpenSCAP](../../../docs/lessons/L21-scanning-with-openscap.de.md): Data Streams, Ergebniszustände, Anwendbarkeit, Berichte - die Konzepte vor dieser Übung.
- Lektion [L10 - Compliance-Berichte](../../../docs/lessons/L10-compliance-reporting.de.md): Befunde als Daten, und warum `not-applicable` einen Grund braucht.
- Übung [6.05 - Tailoring](../6.05-tailored-profile/README.de.md): derselbe Scan mit einem eigenen Profil.
- [OpenSCAP-Handbuch](https://github.com/OpenSCAP/openscap/blob/main/docs/manual/manual.adoc) - `oscap xccdf eval`, Ergebnisse, Berichte.

## Musterlösung

Zeig sie mit `lab solution 6.04`, wende sie mit `lab solve 6.04` an (sie schreibt `reports/` und
`summary.json` nach `/lab/work/6.04/`).
