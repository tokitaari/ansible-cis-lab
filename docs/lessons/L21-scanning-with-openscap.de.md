# L21 - Scannen mit OpenSCAP: Data Streams, Ergebnisse und was nicht geprüft wurde

*[English](L21-scanning-with-openscap.md)*

| Übungen | CIS-Abschnitte | Lesezeit | Baut auf |
|---|---|---|---|
| 6.04 | - | ~20 Min. | L10, L14, L17 |

Eine Rolle, die über sich selbst berichtet, prüft das, woran ihr Autor gedacht hat. Ein Scanner bringt
fremde Regeln mit und wertet sie auf demselben Host aus. Diese Lektion zeigt, was OpenSCAP liest, was
es meldet und warum das gefährlichste Ergebnis eines Scans ein leeres ist, das grün aussieht.

## Lernziele

Nach dieser Lektion kannst du ...

- [ ] die Teile eines SCAP-Data-Streams nennen und sagen, wofür jeder da ist
- [ ] die Profile eines Data Streams finden und mit einem davon scannen
- [ ] die drei Exit-Codes von `oscap xccdf eval` und die Ergebniszustände einer Regel erklären
- [ ] auf drei Ebenen erklären, warum eine Regel `notapplicable` ist
- [ ] einen sauberen Host von einem Host unterscheiden, der nicht geprüft wurde
- [ ] zwischen XCCDF-Ergebnissen, ARF und HTML-Bericht wählen

## Theorie

### Was ein Scanner braucht: Engine und Inhalte

OpenSCAP ist die Engine: die Bibliothek und der Befehl `oscap`. Von CIS weiß sie nichts. Die Regeln
kommen als *Inhalte* (Content) in den Formaten von SCAP, dem Security Content Automation Protocol
des NIST:

| Teil | Enthält | Vergleichbar mit |
|---|---|---|
| XCCDF | die Checkliste: Regeln mit Text, Schweregrad und Korrekturen, Werte und die Profile, die sie auswählen | dem Benchmark-PDF |
| OVAL | die technischen Tests: welche Datei, welches Paket, welcher Wert | dem Audit-Befehl einer Empfehlung |
| CPE | Namen für Plattformen und die Tests, die sie erkennen | einer `when`-Bedingung auf Facts |
| OCIL | Fragen an einen Menschen, wo kein Test möglich ist | einer *Manual*-Empfehlung |

Ein *Data Stream* packt alles in eine XML-Datei, bei den Inhalten hier `ssg-<produkt>-ds.xml` genannt.
SSG steht für SCAP Security Guide, den Namen der Pakete; das Projekt dahinter heißt ComplianceAsCode
(L22). Im Control-Node liegen zwei Data Streams in `/opt/cac/ds`. Sieh in einen hinein:

```bash
oscap info --profiles /opt/cac/ds/ssg-debian13-ds.xml
oscap info --profile cis_level1_server /opt/cac/ds/ssg-debian13-ds.xml
```

Der erste Befehl listet die Profile auf: ID, Doppelpunkt, Titel. Neben CIS gibt es weitere, etwa die
der französischen Behörde ANSSI. Der zweite zeigt ein Profil. `oscap` nimmt den kurzen Namen, solange
er eindeutig ist; die vollständige ID ist `xccdf_org.ssgproject.content_profile_cis_level1_server`.

### Ein Scan und seine drei Exit-Codes

Der Control-Node ist selbst ein Debian 13, du kannst ihn also ohne Target scannen. Der Scan liest nur:

```bash
mkdir -p /tmp/l21 && cd /tmp/l21
oscap xccdf eval --profile anssi_bp28_minimal --results results.xml --report report.html /opt/cac/ds/ssg-debian13-ds.xml > scan.txt 2> scan.err
echo "exit code $?"
tr -d '\r' < scan.txt | grep '^Result' | sort | uniq -c
```

`oscap` gibt für jede ausgewählte Regel Titel, Regel und Ergebnis aus. Der Exit-Code fasst zusammen:

| Exit-Code | Bedeutung |
|---|---|
| 0 | der Scan lief, und keine Regel endete mit `fail`, `error` oder `unknown` |
| 2 | der Scan lief, und mindestens eine Regel endete mit `fail`, `error` oder `unknown` |
| 1 | der Scan lief nicht: unbekanntes Profil, unlesbare Datei |

2 ist also noch kein Befund: Ob eine Regel fehlschlug oder ihr Test scheiterte, steht nur in den
Ergebnissen. Hier ist der Code 2. Dieser Scan läuft als dein Benutzer, nicht als root. Manche Tests können dann nicht
lesen, was sie brauchen, ein echter Scan läuft deshalb mit `become`. Für eine Frage genügt eine Regel:

```bash
oscap xccdf eval --profile cis_level1_server --rule xccdf_org.ssgproject.content_rule_file_permissions_etc_shadow /opt/cac/ds/ssg-debian13-ds.xml
```

In einem Playbook darf 2 das Play nicht anhalten, 1 muss es. Dieselbe Regel aus Ansible:

```yaml
- name: Scan one rule and keep the two kinds of failure apart
  hosts: localhost
  gather_facts: false
  tasks:
    - name: Evaluate the permissions of /etc/shadow
      ansible.builtin.command:
        argv:
          - oscap
          - xccdf
          - eval
          - --profile
          - cis_level1_server
          - --rule
          - xccdf_org.ssgproject.content_rule_file_permissions_etc_shadow
          - /opt/cac/ds/ssg-debian13-ds.xml
      register: shadow_scan
      changed_when: false
      failed_when: shadow_scan.rc == 1   # 2 = sieh in die Ergebnisse, der Scan selbst lief

    - name: Show the result
      ansible.builtin.debug:
        msg: "{{ shadow_scan.stdout | regex_findall('^Result\\s+(\\w+)', multiline=True) | first }}"
```

Das Modul `command` nennt jeden Exit-Code außer 0 einen Fehler; `failed_when` ersetzt dieses Urteil.
`changed_when: false` sagt, dass der Task nur nachgesehen hat.

### Ein Ergebnis je Regel

| Zustand | Bedeutung | Sagt er etwas über den Host? |
|---|---|---|
| `pass` | der Test fand, was die Regel verlangt | ja |
| `fail` | der Test fand etwas anderes | ja |
| `error` | der Test selbst ist gescheitert | nein, sieh dir die Meldung an |
| `unknown` | der Test konnte nicht entscheiden | nein |
| `notapplicable` | die Regel ist nicht für diese Plattform gedacht | nein |
| `notchecked` | es gibt keinen automatischen Test | nein, ein Mensch muss nachsehen |
| `notselected` | das Profil enthält die Regel nicht | nein |
| `informational` | gemeldet, aber nicht gezählt | nein |
| `fixed` | nicht bestanden und während dieses Scans repariert | ja |

Nur die Zeilen mit *ja* sind Aussagen über den Host. Ein Score ist noch einen Schritt weiter weg: Der
SCAP-Score setzt die bestandenen Regeln ins Verhältnis zu den ausgewerteten, und er sagt nicht, wie
viele das waren.

### Warum eine Regel `notapplicable` ist

`oscap` entscheidet in drei Schritten, ob es einen Test ausführt:

1. **Der Benchmark.** Der Data Stream nennt die Betriebssysteme, für die er geschrieben ist, als
   CPE-Namen. Passt keiner davon zum Host, ist *jede* Regel `notapplicable`.
2. **Die Gruppe.** Eine Gruppe von Regeln kann eine eigene Bedingung haben, etwa ein installiertes
   Paket.
3. **Die Regel.** Dasselbe für eine einzelne Regel.

Schritt 1 siehst du, wenn du den Control-Node mit den Inhalten für Ubuntu scannst:

```bash
oscap xccdf eval --profile cis_level1_server /opt/cac/ds/ssg-ubuntu2604-ds.xml > other.txt 2> other.err
echo "exit code $?"
tr -d '\r' < other.txt | grep '^Result' | sort | uniq -c
```

Exit-Code 0 und 442-mal `notapplicable` (gemessen mit den Inhalten im Control-Node). Nichts schlug
fehl, weil nichts geprüft wurde. Ein Job, der nur den Exit-Code ansieht, meldet diesen Host als sauber.

Die Schritte 2 und 3 erklären die lange Liste von `notapplicable` in Containern. Die Inhalte kennen die
Bedingung `machine`, die nach `/.dockerenv` und `/run/.containerenv` sucht, und `system_with_kernel`,
die nach einem installierten Kernel-Paket sucht. Im Profil CIS Level 1 Server für Debian 13 hängen 228
von 427 Regeln am Kernel-Paket und 7 an `machine`. Alle SSH-Regeln des Profils gehören zu den 228: Ein
Container-Image hat meist kein Kernel-Paket, und die Autoren nehmen an, dass darin auch kein eigener
SSH-Server läuft.

Stell also zu jedem Scan zwei Fragen: Wie viele Regeln schlugen fehl, und wie viele wurden ausgewertet?

### Ergebnisse, ARF und der Bericht

| Option | Schreibt | Für |
|---|---|---|
| `--results <datei>` | die Checkliste und ein `TestResult` mit einem `rule-result` je Regel | Skripte, spätere Korrekturen (L22) |
| `--results-arf <datei>` | dasselbe in ARF, einer Hülle mit Data Stream, Ergebnissen und Angaben zum Host | Systeme, die Scans sammeln |
| `--report <datei>` | eine HTML-Seite mit Befunden, Beschreibungen und Korrekturen | Menschen |

Ein Scan kann alle drei schreiben. Sie sind groß, mehrere Megabyte je Host, weil die ganze Checkliste
darin steckt. Und sie sind heikel: eine Liste von allem, was auf einem Host offen ist. Auf dem Target
gehören sie in ein Verzeichnis, das nur root lesen kann.

Die Option `--remediate` führt die Korrekturen der nicht bestandenen Regeln direkt nach dem Scan aus.
Sie ändert das System ohne Probelauf, ohne Diff und ohne dass deine Rolle davon weiß. Dieses Lab nutzt
sie nicht; L22 zeigt den anderen Weg.

## CIS-Hintergrund

Das CIS hat einen eigenen Scanner, CIS-CAT, mit eigenen Inhalten. Die CIS-Profile von ComplianceAsCode
schreibt ein anderes Projekt nach denselben PDFs. Unterschiede sind normal: eine Auslegung, eine
Benchmark-Version, eine Regel, die noch nicht automatisiert ist. Manche Profile nennen sich im Titel
selbst *Draft*, also Entwurf; zum Zeitpunkt des Schreibens tun das die für Fedora und Ubuntu 26.04.

*Automated* und *Manual* (L01) kehren hier wieder. Eine manuelle Empfehlung hat keinen Test, sie ist
also `notchecked` oder fehlt. Ein Scan deckt nie den ganzen Benchmark ab, und ein Bericht sollte das
sagen.

## Plattformunterschiede

| os_family | Scanner-Paket | Inhalte für das Release im Lab |
|---|---|---|
| Debian | `openscap-scanner` | aus dem Control-Node: `ssg-debian13-ds.xml`, `ssg-ubuntu2604-ds.xml` |
| RedHat | `openscap-scanner` | Paket `scap-security-guide`; `ssg-fedora-ds.xml` auf fedora, `ssg-rl10-ds.xml` auf rocky |
| Suse | im Lab nicht genutzt | das Projekt hat Inhalte für openSUSE und SLES |
| Alpine | `openscap` | keine |
| Archlinux | `openscap` | keine |

Debian und Ubuntu packen die Inhalte als `ssg-debian` und `ssg-debderived`. Ein Paket, das älter ist
als das Release deiner Distribution, hat keinen Data Stream dafür - prüfe das mit `oscap info`, nie am
Namen des Pakets.

### In den Lab-Containern

Der Scan funktioniert in den Containern, sieht aber weniger als auf einer VM: Dateirechte, Konten und
Pakete werden ausgewertet, SSH, sysctl, Audit und Partitionen nicht. Auf dem rocky-Target werten die
Inhalte aus dem Paket gar keine Regel aus; genau deshalb nutzt Übung 6.04 diesen Host. Siehe auch
[Container-Grenzen](../CONTAINER_LIMITS.de.md).

## Stolperfallen

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Ein grüner Scan auf einem schlecht konfigurierten Host | jede Regel ist `notapplicable`, Exit-Code 0 | die ausgewerteten Regeln zählen; `oscap info` mit `/etc/os-release` vergleichen |
| `No profile matching suffix ... was found` | das Profil heißt in diesem Data Stream anders | `oscap info --profiles <datei>` |
| `grep '^Result.*pass'` klappt, das Trennen am Tabulator nicht | `oscap` schreibt nach dem Wort `Result` einen Wagenrücklauf | mit `tr -d '\r'` entfernen oder das XML lesen |
| Der Ansible-Task scheitert, obwohl der Scan lief | Exit-Code 2 bedeutet irgendwo `fail`, `error` oder `unknown` | `failed_when` auf Exit-Code 1 |
| Viele Ergebnisse sind `unknown` oder `error` | der Scan lief ohne root | `become: true` |
| Eine Warnung zu einer entfernten Komponente | der Data Stream verweist auf einen Schwachstellen-Feed | bei einem Konfigurations-Scan ignorieren |
| Eine andere Zahl von Regeln als im Vormonat | die Inhalte wurden aktualisiert | die Version der Inhalte mit den Ergebnissen festhalten |

## Übungen

| Übung | Was diese Lektion vorbereitet |
|---|---|
| [6.04](../../exercises/stage6-beyond-the-benchmark/6.04-openscap-scan/README.de.md) | Profile und Data Streams, die drei Exit-Codes, Ergebniszustände, der leere grüne Scan, Ergebnisse und Bericht holen |

Starte eine Übung mit `lab start <id>`; `lab show <id>` gibt ihre README aus.

## Selbstkontrolle

1. Ein nächtlicher Scan von 300 Hosts meldet für 20 davon "0 nicht bestandene Regeln". Was fragst du
   zuerst?

   <details><summary>Antwort</summary>

   Wie viele Regeln auf diesen 20 Hosts ausgewertet wurden. Mit Inhalten für ein anderes
   Betriebssystem ist jede Regel `notapplicable`, keine schlägt fehl, und der Exit-Code ist 0. Sauber
   ist ein Host nur, wenn Regeln ausgewertet wurden und keine davon fehlschlug.

   </details>

2. Dein Playbook führt `oscap xccdf eval` mit `failed_when: false` aus, "weil es an jedem Befund
   scheitert". Was geht später schief?

   <details><summary>Antwort</summary>

   Auch Exit-Code 1 wird verschluckt. Nach einem Tippfehler im Profil, oder wenn der Data Stream
   fehlt, läuft kein Scan, und das Play holt die Ergebnisse des letzten erfolgreichen. Akzeptiere 0
   und 2, und lass 1 scheitern.

   </details>

3. Im Container sind 228 Regeln `notapplicable`, weil es kein Kernel-Paket gibt. Darfst du sie als
   bestanden melden, weil der Host ohnehin eigene Kernel-Einstellungen hat?

   <details><summary>Antwort</summary>

   Nein. `notapplicable` sagt nichts über den Host. Die SSH-Regeln gehören dazu, und auf den Targets
   läuft ein SSH-Server. Melde sie mit Grund als nicht ausgewertet, und prüfe sie auf anderem Weg: mit
   dem Audit-Modus deiner Rolle oder mit dem Scan einer VM.

   </details>

4. Warum bekommt derselbe Host von OpenSCAP mehr Befunde als von deiner 5.01-Rolle?

   <details><summary>Antwort</summary>

   Das Profil hat mehr Regeln als deine Rolle Controls, und manche liest es anders. Genau dafür ist
   eine zweite Meinung da. Geh die Unterschiede einzeln durch: eine Lücke in der Rolle, eine Ausnahme,
   die du schon beschlossen hast, oder eine Auslegung, die du nicht teilst.

   </details>

5. Ein Kollege schickt dir den HTML-Bericht und möchte ein Skript, das Befunde zählt. Worum bittest du
   stattdessen?

   <details><summary>Antwort</summary>

   Um die Datei aus `--results`. Der Bericht ist für Menschen gemacht, und sein Aufbau kann sich mit
   jedem Release ändern. Die XCCDF-Ergebnisse haben je Regel ein Element `rule-result` mit einem
   `result`.

   </details>

## Weiterführendes

- Übung [6.04](../../exercises/stage6-beyond-the-benchmark/6.04-openscap-scan/README.de.md) - vier Hosts scannen und die Ergebnisse beurteilen.
- [L10 - Compliance-Berichte](L10-compliance-reporting.de.md) - Befunde als Daten und die Zustände des Lab-eigenen Berichts.
- [L17 - Was die Container nicht zeigen](L17-what-containers-cannot-show.de.md) - die Bereiche, die eine echte Maschine brauchen.
- [OpenSCAP-Handbuch](https://github.com/OpenSCAP/openscap/blob/main/docs/manual/manual.adoc) - alle Optionen von `oscap`.
- [NIST: Security Content Automation Protocol](https://csrc.nist.gov/projects/security-content-automation-protocol) - die Standards hinter XCCDF, OVAL und CPE.
- [ComplianceAsCode: die Plattform `system_with_kernel`](https://github.com/ComplianceAsCode/content/blob/master/shared/applicability/system_with_kernel.yml) - die Bedingung hinter den meisten `notapplicable` in einem Container.
- [Glossar](../GLOSSARY.de.md) - Begriffe dieser Lektion: applicability, ARF, CPE, data stream, OpenSCAP, OVAL, SCAP, XCCDF
