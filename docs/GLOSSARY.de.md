# Glossar

*[English](GLOSSARY.md)*

Kurze Erklärungen der Begriffe, die die Lektionen und Aufgaben verwenden, sortiert nach dem
englischen Begriff, wie er in Ansible, im Code und in den Handbuchseiten steht; wo die
Lektionen einen deutschen Begriff verwenden, steht er in Klammern dahinter. Jeder Eintrag
verweist auf den Abschnitt der Lektion, der ihn ausführlich erklärt. Im Lab öffnet
`lab lesson <n>` eine Lektion und `lab docs glossary` diese Seite.


## A

- **ad-hoc command** (Ad-hoc-Kommando) - `ansible <pattern> -m <modul> -a <argumente>`: ein Modul auf vielen Hosts, ohne Playbook. Gut, um den Ist-Zustand anzusehen. ([L00](lessons/L00-lab-and-ansible-basics.de.md#inventar-und-patterns))
- **AIDE** - Advanced Intrusion Detection Environment: speichert Prüfsummen und Attribute von Dateien in einer Datenbank (der Baseline) und meldet später, was davon abweicht. ([L09](lessons/L09-auditing-and-integrity.de.md#aide-baseline-prüfung-update))
- **allow and deny lists** (Allow- und Deny-Listen) - `cron.allow` / `cron.deny` und `at.allow` / `at.deny` entscheiden, wer `crontab` und `at` benutzen darf. Eine vorhandene Allow-Datei gewinnt; bestehende Jobs bleiben unberührt. ([L06](lessons/L06-job-schedulers.de.md#wer-planen-darf-allow--und-deny-listen))
- **`always` (tag)** - Besonderes Tag: der Task läuft auch, wenn `--tags` andere Tags auswählt. Nur `--skip-tags always` hält ihn an. ([L07](lessons/L07-roles-tags-project-structure.de.md#tags-auswählen-was-läuft))
- **ansible-builder** - Werkzeug, das eine Definition für ein Execution Environment (`execution-environment.yml`, Schema-Version 3) in einen Build-Kontext verwandelt (`ansible-builder create`) und das Image mit Podman oder Docker baut (`build`). ([L20](lessons/L20-execution-environments.de.md#die-definitionsdatei))
- **ansible-navigator** - Kommandozeilenwerkzeug, das Playbooks mit Podman oder Docker in einem Execution Environment ausführt: `ansible-navigator run site.yml --eei <image>`. ([L20](lessons/L20-execution-environments.de.md#wo-ees-laufen))
- **`any_errors_fatal`** - Play-Schlüsselwort: ein Fehler auf einem Host beendet das Play für alle Hosts. ([L14](lessons/L14-production-rollout.de.md#fehlersemantik-wer-hält-an-wenn-etwas-scheitert))
- **applicability** (Anwendbarkeit) - Ob eine Regel für das gescannte System gedacht ist. OpenSCAP entscheidet das für den ganzen Benchmark, eine Gruppe und eine Regel; wenn nicht, ist das Ergebnis `notapplicable` und sagt nichts über den Host. ([L21](lessons/L21-scanning-with-openscap.de.md#warum-eine-regel-notapplicable-ist))
- **ARF** - Asset Reporting Format: eine XML-Datei mit Data Stream, Scan-Ergebnissen und Angaben zum Host, gemacht für Systeme, die Scans sammeln. ([L21](lessons/L21-scanning-with-openscap.de.md#ergebnisse-arf-und-der-bericht))
- **`assert`** - `ansible.builtin.assert` schlägt fehl, wenn eine Bedingung falsch ist - das Werkzeug, um Eingaben vor der ersten Änderung zu prüfen. ([L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#ausnahmen-sind-datensätze-und-eingaben-werden-geprüft-bevor-etwas-läuft))
- **`async` / `poll` / `async_status`** - Einen Task im Hintergrund auf dem Target ausführen: `async` ist die maximale Laufzeit in Sekunden, `poll: 0` kehrt sofort zurück, `async_status` fragt das Ergebnis später ab. ([L09](lessons/L09-auditing-and-integrity.de.md#langlaufende-tasks-async-poll-und-async_status))
- **at** - Plant einen Job, der einmal zu einer bestimmten Zeit läuft (`atd` führt ihn aus). ([L06](lessons/L06-job-schedulers.de.md#woher-jobs-kommen-und-mit-wessen-rechten-sie-laufen))
- **attack surface** (Angriffsfläche) - Alles, was ein Angreifer erreichen oder missbrauchen kann. Härtung verkleinert sie in Schichten: installiert, laufend, beim Start aktiviert. ([L03](lessons/L03-base-hardening.de.md#angriffsfläche-in-schichten-installiert-laufend-aktiviert))
- **audit mode** (Audit-Modus) - Ein Lauf der Rolle, der nur prüft und berichtet und nichts ändert. Im Lab nutzt er dieselben Tasks wie der Enforce-Modus, als Trockenlauf. ([L10](lessons/L10-compliance-reporting.de.md#ein-codepfad-für-audit-und-enforce))
- **auditd** - Der Daemon, der die Datensätze des Audit-Subsystems im Kernel auf die Platte schreibt. Welche Ereignisse aufgezeichnet werden, legen Audit-Regeln fest; `augenrules` fügt die Dateien in `/etc/audit/rules.d/` zusammen und lädt sie. ([L09](lessons/L09-auditing-and-integrity.de.md#das-audit-subsystem-der-kernel-zeichnet-auf-der-daemon-speichert))
- **authselect** - Das Werkzeug der Red-Hat-Familie, das den PAM-Stack aus einem Profil schreibt. Handänderungen an den erzeugten Dateien werden überschrieben. ([L08](lessons/L08-accounts-and-pam.de.md#pam-typen-controls-und-wer-den-stack-schreibt))
- **Automated / Manual** - Bewertungsstatus einer CIS-Empfehlung: eine *Automated* kann ein Werkzeug prüfen und zählt im CIS-CAT-Score, eine *Manual* braucht einen Menschen. Vor November 2020: Scored / Not Scored. ([L01](lessons/L01-cis-benchmarks.de.md#aufbau-einer-empfehlung))

## B

- **batch** (Welle) - Eine Gruppe von Hosts in einem Rollout mit `serial`. Die nächste Welle beginnt, wenn die vorige fertig ist. ([L14](lessons/L14-production-rollout.de.md#wellen-wellenlisten-und-die-prüfung-nach-jeder-welle))
- **`become`** - Die Rechteausweitung von Ansible: der Task läuft auf dem Target als anderer Benutzer, standardmäßig als root (im Lab über sudo). ([L00](lessons/L00-lab-and-ansible-basics.de.md#das-lab-ein-control-node-acht-targets))
- **bindep** - Format für Systempaket-Anforderungen: ein Paket je Zeile mit Plattform- und Profil-Selektoren, z. B. `openssh-clients [platform:rpm]`. ansible-builder installiert nur die Zeilen ohne Profil. ([L20](lessons/L20-execution-environments.de.md#von-der-definition-zum-image-create-der-kontext-vier-stufen))
- **`blacklist` (modprobe)** - Sagt `modprobe`, die eigenen Aliasse eines Moduls zu ignorieren. Ein ausdrückliches Laden über den Namen stoppt es nicht; `install <modul> /bin/false` schon. ([L05](lessons/L05-kernel-modules-and-sysctl.de.md#kernelmodule-wer-sie-lädt-und-was-modprobed-stoppen-kann))
- **`block` / `rescue` / `always`** - Gruppiert Tasks. `rescue` läuft, wenn ein Task im Block scheitert, `always` läuft in jedem Fall - ein Weg zurück nach einer gescheiterten Änderung. ([L02](lessons/L02-safe-changes.de.md#ein-weg-zurück-das-risiko-ordnen))
- **build context (ansible-builder)** (Build-Kontext) - Das Verzeichnis, das `ansible-builder create` schreibt: ein `Dockerfile` (Docker) oder `Containerfile` (Podman) und `_build/` mit den Anforderungen und Skripten. Eine Container-Runtime baut daraus das Image. ([L20](lessons/L20-execution-environments.de.md#von-der-definition-zum-image-create-der-kontext-vier-stufen))

## C

- **callback plugin** (Callback-Plugin) - Python-Klasse in `callback_plugins/`, die Ansible bei Ereignissen eines Laufs aufruft (Task fertig, Host gescheitert, Lauf vorbei). Ein `stdout`-Callback gibt das Play aus; andere schreiben daneben Dateien oder eine Zusammenfassung, und ein Fehler in ihnen ergibt nur eine Warnung. ([L19](lessons/L19-own-plugins.de.md#ein-callback-plugin))
- **`callbacks_enabled`** - Liste der Callbacks, die laufen, obwohl sie `CALLBACK_NEEDS_ENABLED = True` setzen; im Lab als `ANSIBLE_CALLBACKS_ENABLED` gesetzt, weil Ansible wegen `ANSIBLE_CONFIG` eine `./ansible.cfg` ignoriert. ([L19](lessons/L19-own-plugins.de.md#einen-callback-aktivieren-und-ihm-optionen-geben))
- **canary** - Die erste, kleine Welle eines Rollouts, auf Vielfalt ausgewählt. Ein Problem zeigt sich dort, bevor sich die ganze Flotte geändert hat. ([L14](lessons/L14-production-rollout.de.md#wellen-wellenlisten-und-die-prüfung-nach-jeder-welle))
- **capability flag** (Fähigkeits-Flag) - Ein Wert in den Plattformdaten, der sagt, was eine Plattform kann (`..._supported: false`). Tasks fragen nach der Fähigkeit, nicht nach dem Betriebssystem. ([L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#plattformdaten-und-fähigkeits-flags))
- **`changed` / `ok`** - Task-Ergebnisse: `changed` heißt, das Modul hat das System geändert, `ok`, dass es schon im beschriebenen Zustand war. Ein zweiter Lauf eines korrekten Playbooks meldet nur `ok`. ([L00](lessons/L00-lab-and-ansible-basics.de.md#idempotenz-den-zustand-beschreiben-nicht-die-schritte))
- **`changed_when` / `failed_when`** - Legen fest, wie Ansible ein Task-Ergebnis bewertet. `raw`, `command` und `shell` können nicht wissen, ob sie etwas geändert haben, also sagst du es ihnen. ([L00](lessons/L00-lab-and-ansible-basics.de.md#wie-ein-modul-läuft))
- **check mode** (Check-Modus) - `--check`: Module melden, was sie ändern würden, ohne es zu ändern. Manche können es nicht vorhersagen (`raw`, `command`) und werden übersprungen, außer mit `check_mode: false`. ([L02](lessons/L02-safe-changes.de.md#check-modus-was-er-vorhersagen-kann-und-was-nicht))
- **CIS Benchmark** - Ein Konfigurationsleitfaden für eine Plattform, im Konsensverfahren vom Center for Internet Security geschrieben, aus nummerierten Empfehlungen. ([L01](lessons/L01-cis-benchmarks.de.md#was-ein-cis-benchmark-ist))
- **CIS Controls** - Die priorisierte Liste von Schutzmaßnahmen des CIS für eine ganze Organisation (Version 8.1). Nicht dasselbe wie die Benchmarks, die einzelne Systeme konfigurieren. ([L01](lessons/L01-cis-benchmarks.de.md#was-ein-cis-benchmark-ist))
- **CIS-CAT** - Das Prüfwerkzeug des CIS: prüft ein System gegen einen Benchmark und berechnet einen Score. ([L01](lessons/L01-cis-benchmarks.de.md#was-ein-cis-benchmark-ist))
- **collection** - Die Einheit, in der Module, Plugins und Rollen ausgeliefert werden, zum Beispiel `ansible.posix` oder `community.general`. Ihr Name ist der erste Teil des FQCN. ([L05](lessons/L05-kernel-modules-and-sysctl.de.md#collections-woher-ansibleposixsysctl-kommt))
- **compliance report** (Compliance-Bericht) - Die Ergebnisse eines Audits pro Host, zu einem Dokument zusammengefasst (im Lab JSON und Markdown), das zeigt, welche Kontrolle wo besteht. ([L10](lessons/L10-compliance-reporting.de.md#von-den-ergebnissen-pro-host-zu-einem-bericht))
- **ComplianceAsCode** - Das Projekt, das Regeln, Tests und Korrekturen für viele Distributionen schreibt und daraus die Inhalte des SCAP Security Guide (SSG) baut. ([L22](lessons/L22-complianceascode-and-tailoring.de.md#die-quellen-regel-control-datei-profil-produkt))
- **control (lab catalogue)** (Kontrolle) - Ein Eintrag in `cis-catalogue/controls.yml`: ein CIS-Abschnitt, den das Lab automatisiert, mit Level, Plattformen und Aufgaben. ([L01](lessons/L01-cis-benchmarks.de.md#der-lab-katalog-controlsyml-und-metayml))
- **control file** (Control-Datei) - In ComplianceAsCode: eine YAML-Datei, die den Empfehlungen eines Benchmarks Regeln, Werte und Level zuordnet. Profile wählen daraus aus. ([L22](lessons/L22-complianceascode-and-tailoring.de.md#die-quellen-regel-control-datei-profil-produkt))
- **control node** (Control-Node) - Die Maschine, auf der Ansible läuft und von der es sich mit den Targets verbindet - im Lab der Container `control`. ([L00](lessons/L00-lab-and-ansible-basics.de.md#das-lab-ein-control-node-acht-targets))
- **CPE** - Common Platform Enumeration: Namen für Betriebssysteme und Software, z. B. `cpe:/o:debian:debian_linux:13`. OpenSCAP entscheidet damit, ob Inhalte zu einem Host passen. ([L21](lessons/L21-scanning-with-openscap.de.md#warum-eine-regel-notapplicable-ist))
- **cron** - Der Daemon, der wiederkehrende Jobs aus den Crontabs, `/etc/crontab`, `/etc/cron.d` und den periodischen Verzeichnissen ausführt. Dateien, deren Eigentümer oder Rechte er nicht akzeptiert, ignoriert er. ([L06](lessons/L06-job-schedulers.de.md#woher-jobs-kommen-und-mit-wessen-rechten-sie-laufen))
- **custom facts** - Dateien in `/etc/ansible/facts.d/*.fact` auf einem Target: statisches JSON oder INI, oder ein ausführbares Programm, das JSON ausgibt. Sie erscheinen unter `ansible_local`. ([L10](lessons/L10-compliance-reporting.de.md#custom-facts-hosts-die-sich-selbst-beschreiben))
- **custom stats (`set_stats`)** - Daten, die ein Play mit `ansible.builtin.set_stats` ans Ende des Laufs übergibt, je Host oder für den Lauf; ein Callback liest sie in `stats.custom`. Mit `aggregate: true` werden Zahlen zweier Aufrufe addiert. ([L19](lessons/L19-own-plugins.de.md#daten-ans-ende-des-laufs-übergeben-set_stats))

## D

- **data stream** - Eine XML-Datei mit Checkliste, Tests und Plattformnamen eines SCAP-Inhalts, z. B. `ssg-debian13-ds.xml`. ([L21](lessons/L21-scanning-with-openscap.de.md#was-ein-scanner-braucht-engine-und-inhalte))
- **dead-man switch** (Totmannschalter) - Ein zeitgesteuerter Job, der eine riskante Änderung zurücknimmt, wenn du sie nicht rechtzeitig bestätigst. Kappt die Änderung deine Verbindung, repariert sich der Host selbst. ([L13](lessons/L13-host-firewall-nftables.de.md#eine-änderung-die-du-vielleicht-nicht-überlebst-der-totmannschalter))
- **default driver (Molecule)** (Default-Driver) - Der einzige eingebaute Driver von Molecule. Mit `managed: false` legt er nichts an und löscht nichts: Das Szenario läuft gegen die Hosts eines Inventars, das du übergibst. ([L18](lessons/L18-testing-roles.de.md#molecule-szenarien-und-sequenzen))
- **`defaults/` and `vars/`** - Zwei Variablen-Verzeichnisse einer Rolle: `defaults/` hat den niedrigsten Rang und ist die Schnittstelle für Nutzer, `vars/` hat einen hohen Rang und hält interne Daten. ([L07](lessons/L07-roles-tags-project-structure.de.md#defaults-und-vars-eine-schnittstelle-und-interne-daten))
- **`delegate_to` / `run_once`** - `delegate_to` führt einen Task auf einem anderen Host aus (oft `localhost`, dem Control-Node), `run_once` nur für den ersten Host der Welle. ([L10](lessons/L10-compliance-reporting.de.md#von-den-ergebnissen-pro-host-zu-einem-bericht), [L14](lessons/L14-production-rollout.de.md#vorabprüfung-und-gate-prüfen-bevor-du-änderst))
- **diff mode** (Diff-Modus) - `--diff`: zeigt Änderungen an Dateien Zeile für Zeile. Mit `--check` ist es eine Vorschau der Änderung. ([L00](lessons/L00-lab-and-ansible-basics.de.md#idempotenz-den-zustand-beschreiben-nicht-die-schritte), [L02](lessons/L02-safe-changes.de.md#check-modus-was-er-vorhersagen-kann-und-was-nicht))
- **drop-in** - Eine Datei in einem `.d`-Verzeichnis, die die Hauptkonfiguration einbindet (`sshd_config.d`, `sudoers.d`, `sysctl.d`). Die Reihenfolge der Dateien entscheidet, welcher Wert gewinnt. ([L03](lessons/L03-base-hardening.de.md#sshd-mehrere-dateien-ein-effektiver-wert))

## E

- **enforce mode** (Enforce-Modus) - Der Lauf der Rolle, der die Targets in den beschriebenen Zustand bringt. Er teilt seinen Codepfad mit dem Audit-Modus. ([L10](lessons/L10-compliance-reporting.de.md#ein-codepfad-für-audit-und-enforce))
- **exception** (Ausnahme) - Eine dokumentierte Abweichung von einer Kontrolle: ein Datensatz mit Kontroll-ID, Begründung und Ablaufdatum, geprüft, bevor etwas läuft. ([L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#ausnahmen-sind-datensätze-und-eingaben-werden-geprüft-bevor-etwas-läuft))
- **execution environment (EE)** - Container-Image mit einem Control-Node, gemacht zum Ausführen von Automatisierung: Python, ansible-core, ansible-runner, Collections, Python- und Systempakete. AWX, Automation Platform und ansible-navigator führen Jobs darin aus. ([L20](lessons/L20-execution-environments.de.md#was-ein-execution-environment-enthält))

## F

- **facts** - Daten, die Ansible über einen Host sammelt (Modul `setup`), zum Beispiel `ansible_facts.os_family`. Im Lab sind die Familien `Debian`, `RedHat`, `Suse`, `Alpine` und `Archlinux`. ([L00](lessons/L00-lab-and-ansible-basics.de.md#facts))
- **faillock** - PAM-Modul (`pam_faillock`), das ein Konto nach einer Anzahl fehlgeschlagener Anmeldungen sperrt; Einstellungen in `faillock.conf`, das Kommando `faillock` zeigt und löscht den Zähler. ([L08](lessons/L08-accounts-and-pam.de.md#zwei-module-im-stack-pwquality-und-faillock))
- **filter plugin** (Filter-Plugin) - Python-Funktion, die in einem Jinja-Ausdruck nach `|` steht und über eine Klasse `FilterModule` in `filter_plugins/` gefunden wird (neben dem Playbook, in einer Rolle, in einer Collection). Ein Problem meldet sie mit `AnsibleFilterError`. ([L19](lessons/L19-own-plugins.de.md#ein-filter-plugin))
- **finding** (Befund) - Das Ergebnis einer Kontrolle auf einem Host, als Datensatz mit einem Status festgehalten - kein gescheiterter Task, der den Lauf anhält. ([L10](lessons/L10-compliance-reporting.de.md#befunde-sind-daten-keine-fehler))
- **`first_found`** - Lookup, das die erste vorhandene Datei aus einer Liste liefert - geschrieben vom spezifischsten Namen (Distribution) bis zu einem allgemeinen. ([L07](lessons/L07-roles-tags-project-structure.de.md#defaults-und-vars-eine-schnittstelle-und-interne-daten), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#plattformdaten-und-fähigkeits-flags))
- **fixture (pytest)** (Fixture) - Ein Wert, den pytest einer Testfunktion über den Namen ihres Arguments übergibt. Die Fixture `host` von testinfra führt die Funktion einmal je Host aus. ([L18](lessons/L18-testing-roles.de.md#testinfra-tests-in-python-gegen-echte-hosts))
- **`ForwardToSyslog`** - journald-Einstellung: eine Kopie jeder Nachricht über einen Socket an einen klassischen Syslog-Daemon geben. Ein rsyslog, das mit `imuxsock` empfängt, braucht sie, eines, das das Journal liest (`imjournal`), nicht. ([L15](lessons/L15-system-logging.de.md#eine-nachricht-mehrere-wege))
- **FQCN** - Vollqualifizierter Collection-Name eines Moduls, etwa `ansible.builtin.copy`. Das Profil `production` von ansible-lint verlangt ihn. ([L05](lessons/L05-kernel-modules-and-sysctl.de.md#collections-woher-ansibleposixsysctl-kommt))

## G

- **Galaxy** - Die zentrale Sammelstelle von Ansible für Rollen und Collections. `ansible-galaxy install -r requirements.yml` installiert sie; pinne eine Version oder einen Commit. ([L14](lessons/L14-production-rollout.de.md#community-rollen-galaxy-git-und-was-du-liest-bevor-du-ausführst))
- **gate** - Eine Prüfung am Anfang eines Rollouts, die ohne ausdrückliche Bestätigung nicht weitermacht: eine Variable ohne Default und ein `assert`. ([L14](lessons/L14-production-rollout.de.md#vorabprüfung-und-gate-prüfen-bevor-du-änderst))
- **`gpgcheck`** - Option von dnf, dnf5 und zypper: die Signatur jedes Pakets gegen die importierten Schlüssel prüfen. Sie steht in `[main]` und in jedem Repository-Abschnitt, und der Wert im Repository gewinnt; dnf5 nennt sie `pkg_gpgcheck`. ([L16](lessons/L16-package-signatures.de.md#dnf-und-dnf5-gpgcheck-an-zwei-stellen))
- **`group_vars` / `host_vars`** - Verzeichnisse neben dem Inventar oder dem Playbook; eine Datei mit dem Namen einer Gruppe oder eines Hosts setzt Variablen für sie. ([L04](lessons/L04-platform-differences-as-data.de.md#woher-variablen-kommen))
- **GRUB password** (GRUB-Passwort) - Ein Superuser und ein PBKDF2-Hash (`password_pbkdf2`, erzeugt mit `grub-mkpasswd-pbkdf2`), nach denen GRUB fragt, bevor jemand die Starteinträge ändert; mit `--unrestricted` starten die Einträge weiter ohne. ([L17](lessons/L17-what-containers-cannot-show.de.md#der-bootloader))

## H

- **handler** - Ein Task, der nur läuft, wenn ein geänderter Task ihn benachrichtigt (`notify`), einmal, am Ende des Plays oder bei `meta: flush_handlers`. ([L02](lessons/L02-safe-changes.de.md#handler-nur-handeln-wenn-sich-etwas-geändert-hat))
- **hook (netfilter)** - Eine Stelle im Paketweg des Kernels (`input`, `output`, `forward`, ...), an der eine nftables-Chain hängt. ([L13](lessons/L13-host-firewall-nftables.de.md#wer-regeln-schreibt-tabellen-hooks-und-deine-eigene-tabelle))
- **`hostvars`** - Die Variablen und Facts jedes Hosts im Inventar, lesbar von jedem Host aus - der Weg, aus vielen Hosts einen Bericht zu bauen. ([L00](lessons/L00-lab-and-ansible-basics.de.md#facts))

## I

- **idempotence step (Molecule)** (Idempotenz-Schritt) - Molecule führt das converge-Playbook ein zweites Mal aus und scheitert, wenn ein Task `changed` meldet. Er findet Tasks, die bei jedem Lauf ändern, keinen falschen Zustand. ([L18](lessons/L18-testing-roles.de.md#eine-leiter-von-tests))
- **idempotency** (Idempotenz) - Derselbe Playbook-Lauf ändert nichts mehr, sobald der Zustand erreicht ist. Du beschreibst den Zustand, nicht die Schritte. ([L00](lessons/L00-lab-and-ansible-basics.de.md#idempotenz-den-zustand-beschreiben-nicht-die-schritte))
- **immutable audit configuration** (Sperre) - `-e 2` als letzte Audit-Regel sperrt die Regeln bis zum nächsten Neustart; niemand kann sie ändern, auch root nicht. ([L09](lessons/L09-auditing-and-integrity.de.md#regeldateien-lade-reihenfolge-und-die-sperre))
- **`import_tasks` / `include_tasks`** - Statisches und dynamisches Einbinden: `import_tasks` wird beim Lesen des Playbooks aufgelöst, `include_tasks` zur Laufzeit (Dateiname aus einer Variablen, in einer Schleife). ([L07](lessons/L07-roles-tags-project-structure.de.md#import_tasks-und-include_tasks-statisch-und-dynamisch))
- **`include_vars`** - Lädt eine Variablendatei zur Laufzeit; ihre Werte haben einen hohen Rang. ([L07](lessons/L07-roles-tags-project-structure.de.md#defaults-und-vars-eine-schnittstelle-und-interne-daten), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#plattformdaten-und-fähigkeits-flags))
- **interpreter discovery** - Wie Ansible das Python auf einem Target wählt. Ein Host ohne Python (Alpine vor 0.02) ist nur mit `raw` erreichbar. ([L00](lessons/L00-lab-and-ansible-basics.de.md#wie-ein-modul-läuft))
- **inventory** (Inventar) - Die Liste der Hosts und Gruppen, mit denen Ansible arbeitet. Das Lab gruppiert seine acht Targets nach Familie (`debian_family`, `redhat_family`, ...). ([L00](lessons/L00-lab-and-ansible-basics.de.md#inventar-und-patterns))

## J

- **Jinja2** - Die Template-Sprache von Ansible: `{{ ausdruck }}`, Filter wie `| default(...)` und `{% ... %}`-Anweisungen. ([L04](lessons/L04-platform-differences-as-data.de.md#jinja2-in-ansible-ausdrücke-filter-undefinierte-werte))
- **journald** - `systemd-journald`, der Protokolldienst der systemd-Hosts: besitzt `/dev/log` und speichert die Nachrichten in einem binären Journal (`journalctl`), flüchtig in `/run/log/journal` oder persistent in `/var/log/journal`. ([L15](lessons/L15-system-logging.de.md#wo-das-journal-liegt-storage-flush-und-größe))

## K

- **keyring** (Schlüsselbund) - Eine Datei oder ein Verzeichnis öffentlicher Schlüssel, deren Signaturen ein Paketmanager akzeptiert: die `Signed-By`-Datei und `trusted.gpg.d` von apt, die rpm-Schlüsseldatenbank, `/etc/pacman.d/gnupg` von pacman, `/etc/apk/keys` von apk. ([L16](lessons/L16-package-signatures.de.md#was-eine-signatur-beweist))

## L

- **lazy container** (Lazy-Container) - Wie ansible-core ab 2.19 Listen und Dicts an ein Plugin übergibt: Unterklassen von `list` und `dict`, die ihre Einträge erst beim Lesen templaten. `isinstance()` nimmt sie an, `type(x) is list` nicht. ([L19](lessons/L19-own-plugins.de.md#daten-aus-einem-play-lazy-container-und-klare-fehler))
- **Level 1 / Level 2** - CIS-Profile: Level 1 ist die praxistaugliche Basis mit wenig Auswirkung, Level 2 ergänzt tiefere Verteidigung, die Funktion kosten kann. Das Lab wählt mit `cis_level`. ([L01](lessons/L01-cis-benchmarks.de.md#profile-und-levels), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#ein-profil-ist-ein-wert))
- **lint profile** (Lint-Profil) - Die Regelsätze von ansible-lint, jeder erweitert den vorigen: `min`, `basic`, `moderate`, `safety`, `shared`, `production`. ([L07](lessons/L07-roles-tags-project-structure.de.md#eine-rolle-linten))
- **`listen` (handlers)** - Handler-Schlüsselwort: Mehrere Handler hören auf ein Thema, ein Task benachrichtigt das Thema, und die Handler laufen in der Reihenfolge des Abschnitts `handlers:`. ([L15](lessons/L15-system-logging.de.md#handler-die-zusammengehören-listen))
- **`login.defs`** - Vorgaben der shadow-Werkzeuge für neue Konten: Passwort-Alterung (`PASS_MAX_DAYS`, ...) und Hash-Verfahren (`ENCRYPT_METHOD`). Bestehende Konten behalten ihre Werte. ([L08](lessons/L08-accounts-and-pam.de.md#alterung-hashing-und-woher-vorgaben-kommen))
- **loop** (Schleife) - `loop:` wiederholt einen Task für jedes Element einer Liste; `item` ist das aktuelle Element. ([L04](lessons/L04-platform-differences-as-data.de.md#schleifen-über-daten))
- **LSM** - Linux Security Module: ein in den Kernel eingebautes Sicherheits-Framework wie SELinux oder AppArmor; `/sys/kernel/security/lsm` listet die aktiven. Ein Container nutzt die des Hosts. ([L17](lessons/L17-what-containers-cannot-show.de.md#mandatory-access-control-selinux-und-apparmor))

## M

- **MAC** (Mandatory Access Control) - Regeln aus einer Policy, die kein Eigentümer einer Datei ändern kann, nicht einmal root - SELinux-Labels, AppArmor-Profile. Das Gegenstück zu den vom Eigentümer gesetzten Dateirechten. ([L17](lessons/L17-what-containers-cannot-show.de.md#mandatory-access-control-selinux-und-apparmor))
- **management channel** (Verwaltungskanal) - Der Weg, über den du einen Host verwaltest - SSH und sudo. Ein Fehler dort sperrt dich aus, darum brauchen diese Änderungen die meiste Sorgfalt. ([L03](lessons/L03-base-hardening.de.md#sudo-drop-ins-reihenfolge-und-der-verwaltungskanal))
- **mask (drop-in)** (Maskieren) - Eine Datei in `/etc` mit dem Namen eines Hersteller-Drop-ins ersetzt es; ein Symlink dieses Namens auf `/dev/null` entfernt es. `systemd-analyze cat-config` zeigt das Ergebnis. ([L15](lessons/L15-system-logging.de.md#journald-dateien-drop-ins-und-der-wirksame-wert))
- **`max_fail_percentage`** - Play-Schlüsselwort: beendet den Lauf, wenn mehr als dieser Anteil der Hosts in der aktuellen Welle gescheitert ist. ([L14](lessons/L14-production-rollout.de.md#fehlersemantik-wer-hält-an-wenn-etwas-scheitert))
- **mode (file)** (Modus) - Die Rechte-Bits einer Datei. Schreib ihn als Zeichenkette in Anführungszeichen (`"0644"`): YAML liest `644` als Dezimalzahl. Ein CIS-Modus ist ein Maximum - strenger besteht. ([L03](lessons/L03-base-hardening.de.md#modi-bits-schreibweise-und-warum-compliance-eine-schranke-ist))
- **`modprobe.d`** - Konfigurationsverzeichnisse von `modprobe`. `install <modul> /bin/false` stoppt das Laden über den Namen; kmod liest die Dateien in Namensreihenfolge und nimmt die erste `install`-Zeile, die es findet. ([L05](lessons/L05-kernel-modules-and-sysctl.de.md#kernelmodule-wer-sie-lädt-und-was-modprobed-stoppen-kann))
- **module** (Modul) - Die Arbeitseinheit: Ansible kopiert es auf das Target und führt es mit Python aus (außer `raw`), es meldet `ok`, `changed` oder `failed`. ([L00](lessons/L00-lab-and-ansible-basics.de.md#wie-ein-modul-läuft))
- **Molecule** - Test-Framework für Rollen: führt die Testsequenz eines Szenarios aus (converge, idempotence, verify ...), gegen Testinstanzen oder Hosts, die es schon gibt. ([L18](lessons/L18-testing-roles.de.md#molecule-szenarien-und-sequenzen))
- **mount options** (Mount-Optionen) - Schalter, die der Kernel auf einen ganzen Mount anwendet: `nodev` ignoriert Gerätedateien, `nosuid` ignoriert Set-User-ID-Bits, `noexec` verweigert den Start von Programmen. Die wirksamen Optionen stehen in `/proc/self/mounts`; `ansible_facts.mounts` lässt `tmpfs`-Mounts weg. ([L17](lessons/L17-what-containers-cannot-show.de.md#partitionen-und-mount-optionen))
- **mutation testing** (Mutationstesten) - Absichtlich verletzen, was ein Test prüft, um ihn scheitern zu sehen. Ein Test, der grün bleibt, wenn sein Gegenstand kaputt ist, prüft nichts. ([L18](lessons/L18-testing-roles.de.md#sollwerte-und-tests-die-scheitern-können))

## N

- **namespaced parameter** - Ein sysctl-Schlüssel mit einer Kopie pro Namespace (die meisten `net.*`-Schlüssel): ein Container kann seinen eigenen setzen. Ein globaler Schlüssel gehört dem Host-Kernel und wird geteilt. ([L05](lessons/L05-kernel-modules-and-sysctl.de.md#ein-kernel-viele-sichten-namespaced-und-globale-parameter))
- **nftables** - Der Linux-Paketfilter (`nft`): Tabellen enthalten Chains, Chains enthalten Regeln. Eine mit `nft -f` geladene Datei wird als eine Transaktion angewandt - alles oder nichts. ([L13](lessons/L13-host-firewall-nftables.de.md#wer-regeln-schreibt-tabellen-hooks-und-deine-eigene-tabelle))
- **`no_log`** - Verbirgt die Argumente und das Ergebnis eines Tasks in der Ausgabe. Ein Geheimnis, das ein Template in eine Datei schreibt, hält es nicht auf. ([L12](lessons/L12-secrets-with-ansible-vault.de.md#no_log-was-es-verbirgt-und-was-nicht))
- **NTS** (Network Time Security) - Authentifiziert die Antworten eines Zeitservers mit aus TLS abgeleiteten Schlüsseln, sodass ein gefälschter Server die Uhr nicht verstellen kann. chrony unterstützt es; Ubuntu aktiviert es seit 25.10 standardmäßig. ([L17](lessons/L17-what-containers-cannot-show.de.md#zeitsynchronisation))

## O

- **OpenSCAP** - Freier Scanner für SCAP-Inhalte; der Befehl heißt `oscap`. Er wertet Regeln aus, schreibt Ergebnisse und Berichte und erzeugt Korrekturen. ([L21](lessons/L21-scanning-with-openscap.de.md#was-ein-scanner-braucht-engine-und-inhalte))
- **OVAL** - Open Vulnerability and Assessment Language: das Format der technischen Tests in einem Data Stream - welche Datei, welches Paket, welcher Wert geprüft wird. ([L21](lessons/L21-scanning-with-openscap.de.md#was-ein-scanner-braucht-engine-und-inhalte))

## P

- **PAM** - Pluggable Authentication Modules: pro Dienst ein Stack von Modulen mit Typ (`auth`, `account`, `password`, `session`) und Control (`required`, `sufficient`, ...). ([L08](lessons/L08-accounts-and-pam.de.md#pam-typen-controls-und-wer-den-stack-schreibt))
- **pattern** - Ein Ausdruck, der Hosts aus dem Inventar auswählt: `targets:!alpine_family` (alle außer einer Gruppe), `debian_family:redhat_family` (Vereinigung). ([L00](lessons/L00-lab-and-ansible-basics.de.md#inventar-und-patterns))
- **pause (lab)** - `./lab.sh pause` hält die Container des Labs an und behält ihren Zustand, `./lab.sh resume` startet sie wieder. `./lab.sh down` entfernt sie dagegen: nach `up` sind die Targets frisch. ([L00](lessons/L00-lab-and-ansible-basics.de.md#das-lab-ein-control-node-acht-targets))
- **`pkg_gpgcheck`** - zypper-Option für die Prüfung der Paketsignatur. Nicht gesetzt, ist sie nur an, solange die Metadaten des Repositorys nicht gültig signiert sind, und steht deshalb nach einer Aktualisierung auf `0`; bei dnf5 ist es der Name von `gpgcheck`. ([L16](lessons/L16-package-signatures.de.md#zypper-drei-schalter-und-ein-service))
- **platform data** (Plattformdaten) - Werte, die sich je Plattform unterscheiden (Paketnamen, Pfade, Gruppen), in Datendateien statt in einem `when` an jedem Task. ([L04](lessons/L04-platform-differences-as-data.de.md#ein-task-viele-plattformen-daten-statt-bedingungen), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#plattformdaten-und-fähigkeits-flags))
- **plugin** (Plugin) - Code, der in Ansible auf dem Control-Node läuft und es erweitert - Filter, Test, Lookup, Callback, Verbindung, Inventar. Ein Modul dagegen läuft auf dem Target. ([L19](lessons/L19-own-plugins.de.md#plugins-laufen-auf-dem-control-node))
- **preflight** (Vorabprüfung) - Das erste Play eines Rollouts: es prüft nur, was die Änderung braucht, und scheitert, bevor sich etwas geändert hat. ([L14](lessons/L14-production-rollout.de.md#vorabprüfung-und-gate-prüfen-bevor-du-änderst))
- **profile (CIS)** (Profil) - Eine Auswahl von Empfehlungen für einen Zweck: Level (1 oder 2) und Art des Systems (Server oder Workstation). In einer Rolle ist ein Profil einfach ein Wert. ([L01](lessons/L01-cis-benchmarks.de.md#profile-und-levels), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.de.md#ein-profil-ist-ein-wert))
- **pwquality** - PAM-Modul (`pam_pwquality`), das ein neues Passwort gegen Regeln wie Mindestlänge und Zeichenklassen prüft; Einstellungen in `pwquality.conf`. ([L08](lessons/L08-accounts-and-pam.de.md#zwei-module-im-stack-pwquality-und-faillock))

## R

- **`raw`** - Modul, das ein Kommando über SSH ohne Python auf dem Target schickt - für den Bootstrap. Es kann nicht sagen, ob es etwas geändert hat, und wird im Check-Modus übersprungen. ([L00](lessons/L00-lab-and-ansible-basics.de.md#wie-ein-modul-läuft))
- **recommendation (CIS)** (Empfehlung) - Ein nummerierter Eintrag eines Benchmarks mit Profil, Bewertungsstatus, Beschreibung, Begründung, Audit und Abhilfe. Nummern können sich zwischen Benchmark-Versionen verschieben. ([L01](lessons/L01-cis-benchmarks.de.md#aufbau-einer-empfehlung))
- **`register`** - Speichert das Ergebnis eines Tasks in einer Variablen, die spätere Tasks nutzen, zum Beispiel in einem `when`. ([L02](lessons/L02-safe-changes.de.md#bedingungen-überspringen-was-nicht-zutrifft))
- **`requires` (meta.yml)** - Lab: die Aufgaben, auf deren Zielzustand eine Aufgabe aufbaut. `lab start` warnt, wenn du sie noch nicht bestanden hast. ([L01](lessons/L01-cis-benchmarks.de.md#der-lab-katalog-controlsyml-und-metayml))
- **reset (lab)** - `./lab.sh reset <host|all>` auf dem Host erzeugt Targets im ursprünglichen, nicht konformen Zustand neu. ([L00](lessons/L00-lab-and-ansible-basics.de.md#das-lab-ein-control-node-acht-targets))
- **role** (Rolle) - Ein Verzeichnis mit festem Aufbau (`tasks/`, `handlers/`, `defaults/`, `vars/`, `templates/`, `files/`, `meta/`), das ein Play als eine Einheit nutzt. ([L07](lessons/L07-roles-tags-project-structure.de.md#eine-rolle-ist-ein-verzeichnis-mit-einem-vertrag))
- **rsyslog** - Ein klassischer Syslog-Daemon: Regeln aus Facility und Priorität schicken Nachrichten in Dateien oder an andere Hosts. `rsyslogd -N1` prüft die ganze Konfiguration. ([L15](lessons/L15-system-logging.de.md#rsyslog-regeln-zwei-syntaxen-und-eine-prüfung-der-ganzen-konfiguration))

## S

- **salt** - Ein Zufallswert, der in einen Passwort-Hash eingeht, damit gleiche Passwörter verschiedene Hashes ergeben. Ein fester Salt macht `password_hash` idempotent. ([L12](lessons/L12-secrets-with-ansible-vault.de.md#ein-passwort-hashen-salt-und-idempotenz))
- **SCAP** - Security Content Automation Protocol: die Formatfamilie des NIST für automatisierte Prüfungen, darunter XCCDF, OVAL und CPE. ([L21](lessons/L21-scanning-with-openscap.de.md#was-ein-scanner-braucht-engine-und-inhalte))
- **scenario (Molecule)** (Szenario) - Ein Verzeichnis `molecule/<name>/` mit `molecule.yml`, `converge.yml` und den Tests; `molecule test -s <name>` führt es aus. ([L18](lessons/L18-testing-roles.de.md#molecule-szenarien-und-sequenzen))
- **secret masking** (Maskierung von Geheimnissen) - Seit ansible-core 2.22 registriert Ansible Werte, die es als geheim kennt (Vault-Werte, das Vault-Passwort, sensible Moduloptionen), und gibt jedes Vorkommen als `$REDACTED$` aus. Eine veränderte Kopie, etwa ein `b64encode` des Werts, wird nicht maskiert. ([L12](lessons/L12-secrets-with-ansible-vault.de.md#no_log-was-es-verbirgt-und-was-nicht))
- **`serial`** - Play-Schlüsselwort: führt das Play in Wellen aus - eine Zahl, ein Prozentsatz oder eine Liste wie `[1, "50%", "100%"]`. ([L14](lessons/L14-production-rollout.de.md#wellen-wellenlisten-und-die-prüfung-nach-jeder-welle))
- **shadow** - `/etc/shadow` enthält die Passwort-Hashes und die Alterungsfelder der Konten; normale Benutzer dürfen sie nicht lesen. Der Hash beginnt mit `$id$`, das das Verfahren nennt. ([L08](lessons/L08-accounts-and-pam.de.md#konten-datenbanken-passwd-shadow-und-was-das-passwortfeld-sagt))
- **`SigLevel`** - pacman-Einstellung in `[options]` oder einem Repository-Abschnitt: wie streng (`Required`, `Optional`, `Never`) und gegen welche Schlüssel (`TrustedOnly`, `TrustAll`) Pakete und Datenbanken geprüft werden. `pacman-conf` gibt die wirksamen Werte aus. ([L16](lessons/L16-package-signatures.de.md#pacman-siglevel-und-ein-schlüsselbund))
- **`Signed-By`** - Option einer apt-Quelle (deb822-Feld, `signed-by=` im einzeiligen Format): der Schlüsselbund, der als einziger für diese Quelle signieren darf. Ohne sie zählt jeder Schlüssel in `/etc/apt/trusted.gpg.d/`. ([L16](lessons/L16-package-signatures.de.md#apt-signierte-release-dateien-und-signed-by))
- **sshd effective value** (effektiver Wert) - sshd liest Hauptdatei und Drop-ins der Reihe nach und nimmt für fast jedes Schlüsselwort den ersten Wert. `sshd -T` zeigt, was gilt. ([L03](lessons/L03-base-hardening.de.md#sshd-mehrere-dateien-ein-effektiver-wert))
- **stdout callback** (stdout-Callback) - Der eine Callback, der das Play ausgibt (`default`, `ansible.posix.json` ...), gewählt mit `stdout_callback`. Jeder andere Callback läuft neben ihm. ([L19](lessons/L19-own-plugins.de.md#ein-callback-plugin))
- **sudoers** - Die sudo-Konfiguration (`/etc/sudoers` und `sudoers.d`). Eine kaputte Datei kann dich root kosten, darum wird eine neue geprüft, bevor sie gilt (`validate`). ([L03](lessons/L03-base-hardening.de.md#sudo-drop-ins-reihenfolge-und-der-verwaltungskanal))
- **sysctl** - Kernel-Parameter unter `/proc/sys`. Es zählt der laufende Wert; Dateien in den `sysctl.d`-Verzeichnissen setzen ihn beim Start, in der Reihenfolge ihrer Namen. ([L05](lessons/L05-kernel-modules-and-sysctl.de.md#sysctl-laufender-wert-datei-und-die-reihenfolge-der-dateien))
- **syslogd (BusyBox)** - Der Syslog-Daemon von Alpine (OpenRC-Dienst `syslog`): schreibt `/var/log/messages` und rotiert sie selbst (`-s`, `-b`). ([L15](lessons/L15-system-logging.de.md#busybox-syslogd-und-openrc))
- **systemd timer** (systemd-Timer) - Eine Unit, die einen Dienst nach Zeitplan startet - einer der Orte, an denen Jobs außerhalb von cron laufen. ([L06](lessons/L06-job-schedulers.de.md#weitere-orte-an-denen-sich-jobs-verstecken))

## T

- **tag** - Eine Markierung an Tasks, Blöcken oder Rollen; `--tags` und `--skip-tags` wählen, was läuft. `always` und `never` sind besonders. ([L07](lessons/L07-roles-tags-project-structure.de.md#tags-auswählen-was-läuft))
- **tailoring** (Anpassung eines Profils) - Eine kleine XML-Datei mit einem Profil, das ein Profil eines Data Streams erweitert: Regeln ein oder aus, andere Werte. Die Inhalte selbst bleiben unverändert. ([L22](lessons/L22-complianceascode-and-tailoring.de.md#tailoring-eine-kleine-datei-neben-den-inhalten))
- **target** - Ein Host, den Ansible verwaltet (Managed Node). Das Lab hat acht: debian, ubuntu, rocky, alma, fedora, opensuse, arch, alpine. ([L00](lessons/L00-lab-and-ansible-basics.de.md#das-lab-ein-control-node-acht-targets))
- **template** - `ansible.builtin.template` rendert eine Jinja2-Datei mit den Variablen des Hosts und schreibt das Ergebnis auf das Target. ([L04](lessons/L04-platform-differences-as-data.de.md#templates-dateien-aus-variablen))
- **test oracle** (Testorakel) - Woher der Sollwert eines Tests kommt. Er darf nicht der getestete Code sein: Ein Test, der die Variablen einer Rolle liest, besteht bei jedem falschen Wert darin. ([L18](lessons/L18-testing-roles.de.md#sollwerte-und-tests-die-scheitern-können))
- **test sequence (Molecule)** (Testsequenz) - Die Schritte, die `molecule test` der Reihe nach ausführt; `scenario.test_sequence` legt sie fest. ([L18](lessons/L18-testing-roles.de.md#molecule-szenarien-und-sequenzen))
- **testinfra** - pytest-Plugin, das den Zustand von Hosts in Python prüft (`host.file()`, `host.service()` ...). Sein Backend `ansible://` liest ein Ansible-Inventar und verbindet sich mit eigenem `ssh`. ([L18](lessons/L18-testing-roles.de.md#testinfra-tests-in-python-gegen-echte-hosts))
- **`TMOUT`** - Shell-Variable: eine untätige interaktive Shell endet nach so vielen Sekunden. Gesetzt in einem Profil-Skript, darum sieht ein nicht interaktiver Ansible-Task sie nicht. ([L08](lessons/L08-accounts-and-pam.de.md#login-shells-wo-umask-und-tmout-wohnen))
- **`trusted=yes`** - Option einer apt-Quelle (`Trusted: yes` in deb822): die Quelle ohne gültige Signatur annehmen - ohne Warnung. ([L16](lessons/L16-package-signatures.de.md#apt-signierte-release-dateien-und-signed-by))

## U

- **`umask`** - Die Maske, die neuen Dateien Rechte-Bits wegnimmt. Login-Shells setzen sie in ihren Profil-Skripten. ([L08](lessons/L08-accounts-and-pam.de.md#login-shells-wo-umask-und-tmout-wohnen))

## V

- **`validate`** - Parameter von `copy`, `template` und anderen: ein Kommando, das die neue Datei (`%s`) prüft, bevor sie die alte ersetzt. ([L02](lessons/L02-safe-changes.de.md#validate-die-datei-testen-bevor-sie-existiert))
- **variable precedence** (Variablen-Rangfolge) - Die Regeln, welche von mehreren Definitionen einer Variablen gewinnt: `-e` schlägt alles, Rollen-Defaults verlieren gegen jede andere Variable. ([L04](lessons/L04-platform-differences-as-data.de.md#woher-variablen-kommen))
- **Vault** - Ansible Vault verschlüsselt Dateien oder einzelne Werte mit einem Passwort; Vault-IDs unterscheiden mehrere Passwörter. ([L12](lessons/L12-secrets-with-ansible-vault.de.md#vault-dateien-passwörter-ids))
- **verifier (Molecule)** (Verifier) - Das Werkzeug, das im Schritt `verify` von Molecule die Tests ausführt: `ansible` (eine `verify.yml`) oder `testinfra`. ([L18](lessons/L18-testing-roles.de.md#testinfra-tests-in-python-gegen-echte-hosts))

## W

- **`wait_for_connection`** - Wartet, bis ein Host wieder antwortet - nach einer Änderung, die die Verbindung unterbrochen haben kann. ([L13](lessons/L13-host-firewall-nftables.de.md#eine-änderung-die-du-vielleicht-nicht-überlebst-der-totmannschalter))
- **`when`** - Eine Bedingung an einem Task; ist sie falsch, wird der Task übersprungen. An einem Task mit Schleife wird sie pro Element ausgewertet. ([L02](lessons/L02-safe-changes.de.md#bedingungen-überspringen-was-nicht-zutrifft))

## X

- **XCCDF** - Extensible Configuration Checklist Description Format: die Checkliste in einem Data Stream mit Regeln, Werten und Profilen und zugleich das Format der Ergebnisse. ([L21](lessons/L21-scanning-with-openscap.de.md#was-ein-scanner-braucht-engine-und-inhalte))
