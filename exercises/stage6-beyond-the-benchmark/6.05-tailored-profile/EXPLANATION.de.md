# 6.05 - Tailoring: ein eigenes Profil mit dokumentierten Abweichungen: Erklärung

### Was der Check prüft
`lab check 6.05` führt `check.sh` aus; danach lässt `lab` dein `site.yml` noch einmal mit `--check`
laufen und erwartet `changed=0` (`idempotency: true`).

1. **Zwei falsch geschriebene Abweichungen:** Der Check überschreibt `deviations` und startet dein Play
   auf debian, einmal mit der Regel `use_pam_wheel_group_for_sudo`, einmal mit dem Wert
   `var_accounts_user_umaks`. Die übrigen Abweichungen bleiben wie verlangt. Beide Läufe müssen
   scheitern.
2. **Dein `site.yml`** muss auf allen drei Hosts durchlaufen.
3. **Die Tailoring-Dateien:** wohlgeformt, ein Profil `lab_cis_l1`, das das richtige Basisprofil
   erweitert, genau die drei Abweichungen mit den richtigen Werten und in jeder ein `<remark>` aus
   mindestens drei Wörtern.
4. **Die Ergebnisse:** mit deinem Profil gescannt; `use_pam_wheel_group_for_su` ist `notselected`,
   `no_nologin_in_shells` ist `pass` oder `fail`, und der Scan nahm die umask `077`.
5. **Das Korrektur-Playbook:** Es lässt sich einlesen, seine Tags nennen mindestens eine nicht
   bestandene Regel und keine, die bestanden, nicht anwendbar oder abgewählt war.

Nicht geprüft: ob die Begründungen gut sind und ob jemand die Korrekturen ausgeführt hat.

### So funktioniert es

#### Ein Profil, das ein Profil erweitert
Die Tailoring-Datei enthält nur die Unterschiede. `extends` nennt das Basisprofil, `select` schaltet
eine Regel ein oder aus, `refine-value` wählt eine andere Variante eines Werts. Alles andere kommt aus
dem Data Stream, auch nach einem Update: Eine Regel, die das nächste Release in CIS Level 1 aufnimmt,
ist ohne dein Zutun in deinem Profil. Deshalb kopierst du nicht die ganze Regelliste.

Das Basisprofil heißt verschieden, `cis_level1_server` auf Debian und Ubuntu und `cis_server_l1` auf
Fedora. Das Template ist also dasselbe, und die Datei wird je Host geschrieben.

#### Die Begründung reist mit der Datei
XCCDF erlaubt ein `<remark>` in `select` und `refine-value`, aber nicht in `set-value`. Deshalb nutzt
die Musterlösung `refine-value`. Die Ergebnisdatei enthält den gewählten Wert dann als
`<set-value ...>077</set-value>`, und genau das liest der Check: Es belegt, womit der Scanner
gearbeitet hat, nicht, was in der Datei steht.

#### Was `oscap` ignoriert
Drei Fehler, gemessen mit OpenSCAP 1.4.3. Keiner davon ändert den Exit-Code:

| Fehler | Auf stderr | Wirkung |
|---|---|---|
| unbekannte Regel in `select` | `Selector ID(...) does not exist in Benchmark and it will be ignored.` | die Abweichung fehlt |
| unbekannter Wert in `refine-value` oder `set-value` | nichts | der Basiswert bleibt |
| unbekannter `selector` | `Invalid selector '...' ... Using null value instead.` | die Regel vergleicht mit einem leeren Wert |

Die Musterlösung scheitert bei der ersten und der dritten Meldung. Zum zweiten Fehler gibt es keine,
deshalb sucht ein Task nach dem Scan jeden Wert aus `deviations` in den Ergebnissen: Sie führen jeden
Wert der Inhalte als `set-value` auf, ein unbekannter Name fehlt dort. Er vergleicht den Namen, nicht
den Inhalt, denn ein Selektor wie `15_minutes` ist nicht der Wert, für den er steht.

#### Von den Ergebnissen zum Playbook
`generate fix` mit einem Data Stream schreibt Korrekturen für das ganze Profil: 1858 Tasks für CIS
Level 1 auf Ubuntu 26.04. Mit einer Ergebnisdatei schreibt es die der nicht bestandenen Regeln: 13
Tasks im selben Test. Die zweite Datei kann ein Mensch lesen. Zwei Dinge fallen darin auf:
`hosts: all`, ohne `--limit` läuft sie also gegen jeden Host des Inventars, und der Wert `077` aus
deiner Tailoring-Datei in den `vars`. Jeder Task trägt den Namen seiner Regel als Tag.

Das Play schreibt diese Datei und hört dort auf. Generierte Korrekturen kennen die Regel, nicht deinen
Host: Sie hängen Zeilen an Dateien an, die ein Template deiner Rolle verwaltet, installieren Pakete,
und zwei von ihnen können sich gegenseitig aufheben. Nimm den Befund, und behebe ihn in der Rolle.

### Hinweise je Familie

| os_family | Hosts | Was anders ist |
|---|---|---|
| Debian | debian, ubuntu | Data Stream aus dem Control-Node, Basisprofil `cis_level1_server`; die umask-Regeln lesen `/etc/bash.bashrc` und `/etc/profile` |
| RedHat | fedora | Data Stream aus dem Paket, Basisprofil `cis_server_l1`; die umask-Regeln lesen `/etc/bashrc` und `/etc/profile` |

Gemessen in Containern (einfache Images für debian und fedora, das Lab-Image für ubuntu): 4, 24 und 7 nicht bestandene
Regeln auf debian, ubuntu und fedora, jeweils eine weniger als in 6.04, weil D1 die `su`-Regel
herausnimmt.

### Stolperfallen und gemessene Fakten

| Symptom | Ursache | Abhilfe |
|---|---|---|
| Die Regel steht trotz Abwahl in den Ergebnissen | ihr Name ist falsch geschrieben, `oscap` hat nur gewarnt | bei `does not exist in Benchmark` auf stderr scheitern |
| `No profile matching suffix "..." was found` | `--tailoring-file` fehlt, der Data Stream kennt dein Profil nicht | beide Optionen angeben |
| `selected="False"` in der Datei | ein YAML-Boolean, von Jinja ausgegeben | der Filter `lower` |
| Die umask in den Ergebnissen ist `63` oder leer | `077` ohne Anführungszeichen ist in YAML eine Oktalzahl | `"077"` schreiben |
| `generate fix` endet mit Exit-Code 1, `Could not find Profile` | Ergebnisse eines angepassten Profils ohne die Tailoring-Datei | `--tailoring-file` ergänzen |
| `Unable to open file: '/usr/share/openscap/cpe/openscap-cpe-dict.xml'` von `generate fix` auf ubuntu | das Ubuntu-Paket 1.4.3 liefert die Datei nicht mit | harmlos, das Playbook wird mit Exit-Code 0 geschrieben |
| Das Korrektur-Playbook hat Hunderte Tasks | aus dem Data Stream erzeugt | `--result-id ""` und die Ergebnisdatei |
| Eine Regel bleibt `notapplicable`, obwohl sie ausgewählt ist | die Auswahl ändert die Plattformbedingung nicht | eine VM scannen; Tailoring hilft hier nicht |

### Praxis-Hinweise
- Die Tailoring-Datei ist ein Richtliniendokument. Halte `deviations.yml` in Git, lass den
  Sicherheitsbeauftragten den Merge Request freigeben, und gib jedem Datensatz wie in 4.02 einen
  Verantwortlichen und ein Prüfdatum.
- Nimm eine Quelle für Rolle und Scanner. Nimmt 4.02 ein Control aus und das Tailoring nicht, meldet
  der Scan ein akzeptiertes Risiko jede Woche als Fehler, und niemand liest ihn mehr.
- Vergleiche nach einem Update der Inhalte die Regellisten des Basisprofils vorher und nachher. Neue
  Regeln kommen ohne eine Änderung in deinen Dateien.
- Ein Scan mit angepasstem Profil ist nicht "konform zu CIS Level 1". Sag das im Titel des Profils,
  wie es die Musterlösung tut.

### Weiterführend
- Lektion [L22 - ComplianceAsCode und Tailoring](../../../docs/lessons/L22-complianceascode-and-tailoring.de.md): Regeln, Controls, Profile, Inhalte bauen, Tailoring, Korrekturen - die Konzepte vor dieser Übung.
- Lektion [L11 - Profile und Ausnahmen](../../../docs/lessons/L11-profiles-exceptions-and-data-driven-roles.de.md): Ausnahmen als Datensätze.
- Übung [4.02 - Profile und Ausnahmen](../../stage4-advanced/4.02-profiles-and-exceptions/README.de.md): dieselbe Entscheidung in einer Rolle.
- [Dokumentation von ComplianceAsCode](https://complianceascode.readthedocs.io/en/latest/) - Aufbau des Projekts, Profile, Bauen.

## Musterlösung

Zeig sie mit `lab solution 6.05`, wende sie mit `lab solve 6.05` an (sie schreibt `tailoring/`,
`reports/` und `remediation/` nach `/lab/work/6.05/`).
