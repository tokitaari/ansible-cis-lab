# L22 - ComplianceAsCode und Tailoring: von der Regel zum eigenen Profil

*[English](L22-complianceascode-and-tailoring.md)*

| Übungen | CIS-Abschnitte | Lesezeit | Baut auf |
|---|---|---|---|
| 6.05 | - | ~20 Min. | L11, L21 |

L21 hat die Inhalte als fertige Datei benutzt. Diese Lektion öffnet sie: wo die Regeln geschrieben werden,
wie daraus ein Data Stream wird und wie du ein Profil an deine Organisation anpasst, ohne es zu kopieren. Am
Ende steht die Frage, was du mit den Playbooks machst, die sich aus den Inhalten erzeugen lassen.

## Lernziele

Nach dieser Lektion kannst du ...

- [ ] eine Regel, ihren Test und ihren Platz im Benchmark in den Quellen von ComplianceAsCode finden
- [ ] den Unterschied zwischen Control-Datei, Profil und Produkt erklären
- [ ] einen Data Stream mit einem eigenen Profil bauen
- [ ] eine Tailoring-Datei schreiben und zwischen Tailoring und eigenem Profil wählen
- [ ] aus den Ergebnissen belegen, dass eine Abweichung gewirkt hat
- [ ] sagen, wozu ein generiertes Playbook taugt und warum es keine Rolle ersetzt

## Theorie

### Die Quellen: Regel, Control-Datei, Profil, Produkt

ComplianceAsCode hält jede Regel einmal, für alle Distributionen, und setzt sie in Schichten zusammen:

| Schicht | Datei | Beantwortet |
|---|---|---|
| Regel | `linux_os/guide/.../<rule>/rule.yml` | was wird verlangt, warum, wie schwerwiegend |
| Test und Korrektur | ein in `rule.yml` genanntes Template oder `oval/`, `ansible/`, `bash/` daneben | wie wird geprüft, wie wird korrigiert |
| Wert | `<name>.var` | welche Varianten einer Zahl oder eines Textes gibt es |
| Control-Datei | `controls/cis_<product>.yml` | welche Regeln setzen welche Empfehlung um, auf welchem Level |
| Profil | `products/<product>/profiles/<name>.profile` | welche Auswahl trägt einen Namen |
| Produkt | `products/<product>/product.yml` | welches System ist das, und was ist dort anders |

Im Control-Node liegen die Quellen in `/opt/cac/content`, auf dem Commit aus `/opt/cac/REVISION`. Verfolge
eine Empfehlung durch die Schichten:

```bash
cat /opt/cac/REVISION
cd /opt/cac/content
ls products/debian13/profiles
cat products/debian13/profiles/cis_level1_server.profile
grep -n -A 9 'id: 7.1.5' controls/cis_debian13.yml
less linux_os/guide/system/permissions/files/permissions_important_account_files/file_permissions_etc_shadow/rule.yml
```

Das Profil hat eine einzige Auswahlzeile: `cis_debian13:all:l1_server`, alles vom Level `l1_server` aus der
Control-Datei. Die Control-Datei nennt die Regeln einer Empfehlung, hier 7.1.5 mit drei Regeln zu
`/etc/shadow`. Verlangt der Benchmark einen bestimmten Wert, steht er ebenfalls dort, z. B.
`var_accounts_user_umask=027` in 5.4.3.3. Die letzte Datei ist die dritte Regel von 7.1.5. Sie hat keinen
eigenen Test:
`template: file_permissions` mit dem Pfad und dem Modus je Produkt. Aus diesem einen Block macht der Build
einen OVAL-Test, eine Shell-Korrektur und einen Ansible-Task.

`{{%` und `{{{` sind Jinja mit anderen Trennzeichen, ausgewertet beim *Bauen* der Inhalte. So kommen sie
dem Jinja der Ansible-Tasks nicht in die Quere, das erst beim Lauf des Playbooks ausgewertet wird.

### Von den Quellen zum Data Stream

Der Build liest alles für ein Produkt, löst Jinja und Templates auf und fügt es zu einer XML-Datei zusammen.
Die Werkzeuge dafür hat der Control-Node: `cmake`, `ninja`, `xsltproc`, `xmllint` und `oscap`. Probier es mit
einem eigenen Profil aus, in einer Kopie, denn `/opt/cac` kannst du nur lesen:

```bash
mkdir -p /tmp/l22 && cd /tmp/l22
cp -r /opt/cac/content .
cat > content/products/debian13/profiles/lab.profile <<'EOF'
---
documentation_complete: true

title: 'Lab profile'

description: |-
    CIS Level 1 server without the rule about the telnet client.

selections:
    - cis_debian13:all:l1_server
    - '!package_telnet_removed'
EOF
cmake -S content -B build -G Ninja -DSSG_PRODUCT_DEFAULT=OFF -DSSG_PRODUCT_DEBIAN13=ON
ninja -C build debian13-content
oscap info --profiles build/ssg-debian13-ds.xml | grep lab
```

Der Build dauerte auf zwei Prozessoren etwa 30 Sekunden. `SSG_PRODUCT_DEFAULT=OFF` ist wichtig: Ohne diese
Angabe werden alle Produkte gebaut. Das neue Profil wählt dasselbe Level und nimmt mit `!` eine Regel heraus.

Das ist der starke Weg zu einem eigenen Profil. Du kannst auch eine Regel ergänzen, die kein Benchmark kennt.
Der Preis: Du pflegst jetzt Inhalte. Du baust sie, verteilst sie und führst jedes neue Release zusammen.

### Tailoring: eine kleine Datei neben den Inhalten

Eine *Tailoring-Datei* lässt die Inhalte unberührt. Sie enthält ein Profil, das ein Profil des Data Streams
erweitert, und nur die Unterschiede. Der Befehl `autotailor` schreibt eine:

```bash
cd /tmp/l22
autotailor -p lab_no_telnet -u package_telnet_removed -v sshd_idle_timeout_value=600 -o tailoring.xml /opt/cac/ds/ssg-debian13-ds.xml cis_level1_server
cat tailoring.xml
oscap xccdf eval --tailoring-file tailoring.xml --profile xccdf_org.ssgproject.content_profile_lab_no_telnet --results results.xml /opt/cac/ds/ssg-debian13-ds.xml > scan.txt 2> scan.err
echo "exit code $?"
grep 'does not exist' scan.err
```

`-u` schaltet eine Regel ab, `-s` schaltet eine ein, `-v` setzt einen Wert, `-p` benennt das neue Profil. Drei
Elemente tragen eine Abweichung:

| Element | Bewirkt | Kann eine Begründung enthalten (`remark`) |
|---|---|---|
| `select` | schaltet eine Regel ein oder aus | ja |
| `refine-value` | wählt über `selector` eine der Varianten, die die Inhalte anbieten | ja |
| `set-value` | setzt einen beliebigen Text | nein |

`autotailor` schreibt `select` und `set-value`, ohne Begründungen. Für einen Prüfer ist die Begründung das
Wichtigste. Wie die Ausnahmen in L11 gehören Abweichungen in Datensätze mit Begründung, und ein Template kann
aus den Datensätzen die Datei machen.

Was Tailoring nicht kann: einen Test ändern, eine Korrektur ändern oder eine Regel anwendbar machen. Eine
Regel, deren Plattformbedingung nicht passt, bleibt `notapplicable`, ausgewählt oder nicht (L21).

### Trau den Ergebnissen, nicht der Datei

`oscap` ist bei Fehlern in einer Tailoring-Datei großzügig. Eine Regel, die es nicht gibt, wird mit einer
Warnung auf stderr ignoriert; ein Wert, den es nicht gibt, ohne eine. Der Exit-Code ändert sich nicht. Deshalb
durchsucht das Beispiel oben `scan.err`.

Verlässlich ist die Ergebnisdatei. Sie führt jede Regel der Inhalte auf, die abgewählten als `notselected`, und
die benutzten Werte als `set-value`:

```yaml
- name: Read a profile decision from a results file
  hosts: localhost
  gather_facts: false
  vars:
    telnet_rule: xccdf_org.ssgproject.content_rule_package_telnet_removed
  tasks:
    - name: Read the results of the tailored scan
      ansible.builtin.slurp:
        src: /tmp/l22/results.xml
      register: tailored_results

    - name: Make sure that the deviation took effect
      ansible.builtin.assert:
        that: >-
          tailored_results.content | b64decode
          is regex('<rule-result idref="' ~ telnet_rule ~ '"[^>]*>\s*<result>notselected<')
        quiet: true
```

### Zwei Wege, eine Entscheidung

| | Tailoring-Datei | Eigenes Profil in den Inhalten |
|---|---|---|
| Du pflegst | ein paar Zeilen XML | einen Branch der Quellen und einen Build |
| Inhalte aus dem Paket der Distribution | bleiben nutzbar | werden durch deine ersetzt |
| Nach einem Update | neue Regeln des Basisprofils kommen von selbst | sie kommen nach Merge und Build |
| Neue eigene Regeln | nicht möglich | möglich |
| Weitergegeben als | zwei Dateien, die zusammengehören | eine Datei |

Beginne mit Tailoring. Wechsle zu eigenen Inhalten, wenn du eine Regel brauchst, die es nicht gibt.

### Korrekturen als Playbook

Die meisten Regeln bringen Korrekturen mit, und `oscap` schreibt sie als Playbook - für ein ganzes Profil oder
für das, was in einem Scan fehlschlug:

```bash
cd /tmp/l22
oscap xccdf generate fix --fix-type ansible --profile cis_level1_server --output profile.yml /opt/cac/ds/ssg-debian13-ds.xml
oscap xccdf generate fix --fix-type ansible --tailoring-file tailoring.xml --result-id "" --output failed.yml results.xml
grep -c -- '- name:' profile.yml failed.yml
grep -n 'hosts:' failed.yml
```

Die erste Datei hat weit über tausend Tasks, die zweite wenige. Ausgeführt wird hier nichts: `generate fix`
schreibt nur Dateien. `hosts: all` darin ist eine Falle. Im Lab ohne `--limit` gestartet, ändert ein solches
Playbook jedes Target.

Nutze sie als Quelle, nicht als Werkzeug:

- **Gut für:** nachsehen, wie andere eine Regel korrigieren, eine schnelle Korrektur auf einer Wegwerfmaschine,
  die Liste der Tags (jeder Task trägt seine Regel als Tag).
- **Nicht gut für:** Hosts, die eine Rolle verwaltet. Die Tasks fügen einzelne Zeilen in Dateien ein, die dein
  Template ganz schreibt. Beim nächsten Lauf der Rolle sind sie weg, oder beide Werkzeuge ändern die Datei
  abwechselnd.

Der Weg, der hält: Der Scan findet, ein Mensch entscheidet, die Rolle korrigiert, der nächste Scan bestätigt.

Wenn du fertig bist, entferne Kopie und Build, etwa 300 MB:

```bash
rm -rf /tmp/l22
```

## CIS-Hintergrund

Das CIS rechnet damit, dass ein Benchmark angepasst wird. Seine Empfehlungen beschreiben einen Ausgangspunkt,
und seine Texte nennen die Auswirkungen, damit du entscheiden kannst. Ein Audit verlangt nicht "keine
Abweichung", sondern "eine entschiedene Abweichung": wer, warum, bis wann. Eine Tailoring-Datei mit Remarks ist
die technische Hälfte dieser Antwort. Verantwortlicher und Prüfdatum gehören in deine Datensätze, wie in 4.02.

Nach einer Abweichung ist das Ergebnis nicht mehr "CIS Level 1". Gib dem Profil einen Titel, der das sagt.

## Plattformunterschiede

| os_family | Basisprofil von CIS Level 1 Server | Woher die Inhalte im Lab kommen |
|---|---|---|
| Debian | `cis_level1_server` | im Control-Node aus einem festgelegten Commit gebaut |
| RedHat | `cis_server_l1` | Paket `scap-security-guide` |
| Suse | keines auf dem festgelegten Commit (SLES hat z. B. `pci-dss-4`) | im Lab nicht genutzt |
| Alpine | keines | - |
| Archlinux | keines | - |

Eine Tailoring-Datei passt deshalb nicht auf alle Hosts: Der Name hinter `extends` ist verschieden. Die
Regelnamen sind gemeinsam, aber ein Produkt enthält nur die Regeln, die jemand dafür freigeschaltet hat. Prüfe
jede Abweichung auf jedem Produkt.

### In den Lab-Containern

Bauen, Tailoring und das Erzeugen von Playbooks brauchen kein Target und funktionieren im Control-Node ohne
Einschränkung. In den Containern zeigen nur Regeln ohne Kernel-Bedingung eine Wirkung. Eine Abweichung an einer
SSH-Regel ist richtig, das Ergebnis bleibt aber `notapplicable`.

## Stolperfallen

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Eine abgewählte Regel schlägt weiter fehl | ihr Name ist falsch geschrieben, nur stderr sagt es | stderr nach `does not exist in Benchmark` durchsuchen |
| Ein geänderter Wert wirkt nicht | der Name des Werts ist falsch geschrieben, ganz ohne Meldung | `set-value` in den Ergebnissen lesen |
| Das eigene Profil wird nicht gefunden | dem Scan fehlt `--tailoring-file` | beide Optionen angeben, auch bei `generate fix` |
| Ein Build dauert viele Minuten | alle Produkte werden gebaut | `-DSSG_PRODUCT_DEFAULT=OFF` und ein Produkt |
| `Permission denied` beim Ändern der Quellen | `/opt/cac` gehört root | in einer Kopie arbeiten |
| Dem Profil fehlen nach einem Update Regeln | das Basisprofil hat sich geändert | die Regellisten vorher und nachher vergleichen |
| Ein generiertes Playbook ändert alle Targets | `hosts: all` und kein `--limit` | nicht ungeprüft ausführen; immer `--limit` und zuerst `--check --diff` |

## Übungen

| Übung | Was diese Lektion vorbereitet |
|---|---|
| [6.05](../../exercises/stage6-beyond-the-benchmark/6.05-tailored-profile/README.de.md) | Tailoring-Dateien mit Begründung, still ignorierte Abweichungen, der Beleg aus den Ergebnissen, Korrekturen nur für nicht bestandene Regeln |

Starte eine Übung mit `lab start <id>`; `lab show <id>` gibt ihre README aus.

## Selbstkontrolle

1. Deine Organisation lässt 6 von 400 Regeln weg und setzt zwei Werte. Tailoring oder eigenes Profil?

   <details><summary>Antwort</summary>

   Tailoring. Es braucht acht kleine Elemente, die Inhalte aus dem Paket bleiben in Gebrauch, und neue Regeln
   des Basisprofils kommen mit jedem Update. Ein eigenes Profil lohnt sich, wenn du Regeln brauchst, die es
   nicht gibt.

   </details>

2. Die Regelliste des Profils steht in der Control-Datei, nicht in der `.profile`-Datei. Was ist der Vorteil?

   <details><summary>Antwort</summary>

   Die Control-Datei ordnet jeder Empfehlung des Benchmarks einmal Regeln und Level zu. Level 1 und Level 2,
   Server und Workstation sind dann vier Profile mit je einer Zeile, und niemand muss vier lange Listen im
   Gleichschritt halten.

   </details>

3. Ein Scan mit Tailoring-Datei endet wie erwartet mit Exit-Code 2. Ist damit belegt, dass die Abweichungen
   gewirkt haben?

   <details><summary>Antwort</summary>

   Nein. Ignorierte Abweichungen ändern den Exit-Code nicht, und 2 sagt nur, dass irgendeine Regel nicht bestanden ist.
   Sieh in die Ergebnisse: Eine weggelassene Regel ist `notselected`, ein geänderter Wert steht in `set-value`.

   </details>

4. Eine SSH-Regel ist im Container `notapplicable`. Ein Kollege möchte sie mit `select` hinzufügen. Hilft das?

   <details><summary>Antwort</summary>

   Nein. Die Auswahl entscheidet, ob das Profil die Regel enthält, die Plattformbedingung, ob sie ausgewertet
   wird. Die Regel braucht ein System mit Kernel-Paket: Scanne eine VM.

   </details>

5. Warum macht der nächste Lauf deiner Rolle eine Korrektur aus einem generierten Playbook rückgängig, und was
   folgt daraus?

   <details><summary>Antwort</summary>

   Die Rolle schreibt die ganze Datei aus einem Template, und die eingefügte Zeile steht nicht darin. Zwei
   Werkzeuge, die dieselbe Datei verwalten, einigen sich nie. Die Korrektur gehört also in die Rolle; der
   generierte Task zeigt höchstens, wie.

   </details>

## Weiterführendes

- Übung [6.05](../../exercises/stage6-beyond-the-benchmark/6.05-tailored-profile/README.de.md) - ein angepasstes Profil mit dokumentierten Abweichungen.
- [L21 - Scannen mit OpenSCAP](L21-scanning-with-openscap.de.md) - Data Streams, Ergebniszustände, Anwendbarkeit.
- [L11 - Profile, Ausnahmen und datengetriebene Rollen](L11-profiles-exceptions-and-data-driven-roles.de.md) - dieselbe Entscheidung in einer Rolle.
- [ComplianceAsCode: die Inhalte bauen](https://complianceascode.readthedocs.io/en/latest/manual/developer/02_building_complianceascode.html) - Voraussetzungen und Build-Optionen.
- [ComplianceAsCode: Inhalte schreiben](https://complianceascode.readthedocs.io/en/latest/manual/developer/03_creating_content.html) - Regeln, Templates, Controls und Profile im Detail.
- [ComplianceAsCode auf GitHub](https://github.com/ComplianceAsCode/content) - die Quellen und die Releases.
- [Glossar](../GLOSSARY.de.md) - Begriffe dieser Lektion: ComplianceAsCode, control file, tailoring
