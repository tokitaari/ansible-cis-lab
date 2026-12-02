# L20 - Execution Environments: der Control-Node als Container-Image

*[English](L20-execution-environments.md)*

| Übungen | CIS-Abschnitte | Lesezeit | Baut auf |
|---|---|---|---|
| 6.03 | - | ~20 Min. | L00, L19 |

Ein Playbook ist nur die Hälfte eines Laufs; die andere Hälfte ist der Control-Node, der es
ausführt - sein Python, sein ansible-core, seine Collections, die Python-Pakete dahinter, der
SSH-Client. Auf deinem Laptop, in einem CI-Job und auf AWX unterscheiden sie sich, und dasselbe
Playbook verhält sich anders oder gar nicht. Ein *Execution Environment* (EE) packt diese Hälfte
in ein Container-Image: Wer das Image startet, startet denselben Control-Node. Diese Lektion
zeigt, was in ein EE gehört, wie `ansible-builder` aus einer kurzen YAML-Datei ein Image macht und
wie das Lab es baut und ausführt.

## Lernziele

Nach dieser Lektion kannst du ...

- [ ] die Teile eines Control-Nodes nennen, die ein Execution Environment festlegt, und sagen, wo EEs genutzt werden
- [ ] eine Definitionsdatei mit Version 3 für `ansible-builder` lesen und schreiben
- [ ] den Unterschied zwischen `ansible-builder create` und `build` erklären und sagen, was der Build-Kontext enthält
- [ ] den vier Build-Stufen folgen und sagen, woher die Abhängigkeiten der Collections kommen
- [ ] ein EE im Lab bauen und ausführen und sagen, was `./lab.sh ee run` einem einfachen `docker run` hinzufügt
- [ ] vorhersagen, was eine ungepinnte Abhängigkeit, ein Basis-Image ohne RPM oder ein fehlender passwd-Eintrag mit einem Build oder Lauf macht

## Theorie

### Was ein Execution Environment enthält

Führe das im Control-Node aus:

```bash
ansible --version
ansible-galaxy collection list community.general
```

Der erste Befehl nennt die Teile eines Control-Nodes: die Version von ansible-core, das Python,
das es ausführt (`python version`), und wo Module und Collections gefunden werden. Der zweite
zeigt eine Collection und den Pfad, aus dem sie kommt. Im Lab stammen sie aus `control/Dockerfile`
und `control/requirements.txt` - der Control-Node ist schon ein Container. Was er nicht ist, ist
*portabel*: Er ist für dieses Lab gebaut, mit Shell, Editoren und dem Befehl `lab`.

Ein Execution Environment ist ein Container-Image mit einem festen Aufbau, gemacht zum Ausführen
von Automatisierung:

| Teil | In einem EE |
|---|---|
| Python | aus dem Basis-Image oder vom Build installiert (`python_interpreter`) |
| ansible-core | ein gepinntes pip-Paket (`ansible_core`) |
| ansible-runner | der Wrapper, mit dem AWX und navigator einen Lauf im Image starten (`ansible_runner`) |
| Collections | installiert nach `/usr/share/ansible/collections` (`galaxy`) |
| Python-Pakete | deine Liste plus das, was die Collections angeben (`python`) |
| Systempakete | RPM-Pakete im bindep-Format, z. B. ein SSH-Client (`system`) |
| der Benutzer | uid 1000, Gruppe 0, Home `/runner` - jede uid funktioniert über den Entrypoint |

AWX und Ansible Automation Platform führen jeden Job in einem EE aus; `ansible-navigator` führt
Playbooks auf einer Workstation in einem aus; eine CI-Pipeline kann dasselbe mit einfachem
`docker run` tun. Playbook, Inventar und Schlüssel sind nicht im Image - sie werden für den Lauf
eingehängt oder hineinkopiert.

### Die Definitionsdatei

`ansible-builder` liest `execution-environment.yml`. Version 3 des Schemas hat sieben Schlüssel auf
oberster Ebene; vier davon tragen fast jedes EE: `version`, `images`, `dependencies`, `options`.
Ein Beispiel für ein EE mit der Collection `ansible.utils`:

```yaml
---
version: 3
images:
  base_image:
    name: docker.io/library/fedora:44
dependencies:
  python_interpreter:
    package_system: python3
    python_path: /usr/bin/python3
  ansible_core:
    package_pip: ansible-core==2.22.1
  ansible_runner:
    package_pip: ansible-runner==2.4.3
  galaxy:
    collections:
      - name: ansible.utils
        version: 6.1.1
```

- `version: 3` ist Pflicht: Ohne sie nimmt builder das alte Schema 1 an, und die Versionen 1 und
  2 sind seit builder 3.2 veraltet.
- `images.base_image.name` ist das Image, von dem der Build ausgeht. builder installiert Pakete
  mit `dnf` oder `microdnf`, also funktionieren nur RPM-basierte Images - Fedora, CentOS Stream,
  Rocky, AlmaLinux, UBI. Debian, Ubuntu und Alpine scheitern.
- `ansible_core` und `ansible_runner` nehmen einen Wert `package_pip`, der so, wie er ist, an pip
  geht. Ohne Version nimmt pip die neueste.
- `galaxy` nimmt den Inhalt einer `requirements.yml` - inline wie hier, als mehrzeiligen String
  oder als Namen einer Datei neben der Definition. Dasselbe gilt für `python`
  (pip-Anforderungen) und `system` (bindep-Zeilen).
- `options` legt Details des Images fest, z. B. `package_manager_path: /usr/bin/microdnf` für
  Images ohne `dnf`, `user`, `workdir` oder `tags` (Letzteres nur für `ansible-builder build`).

Speichere das Beispiel im Control-Node als `/lab/work/l20/execution-environment.yml` für die
nächsten Abschnitte.

### Von der Definition zum Image: `create`, der Kontext, vier Stufen

`ansible-builder build` tut zwei Dinge: Es schreibt einen *Build-Kontext* und ruft dann eine
Container-Runtime auf, die ihn baut. `ansible-builder create` tut nur das Erste:

```bash
cd /lab/work/l20
ansible-builder create
find context -type f | sort
grep -n '^FROM' context/Dockerfile
```

Der Kontext enthält ein `Dockerfile` und `_build/`: `requirements.yml` mit deinen Collections und
die Skripte, die während des Builds laufen. Eine `requirements.txt` oder `bindep.txt` erscheint
nur, wenn die Definition Einträge unter `python` oder `system` hat - dieses Beispiel hat keine.
Die vier `FROM`-Zeilen sind die vier Stufen:

1. **base** - das Basis-Image plus Python, pip (`ensurepip`), ansible-core und ansible-runner.
2. **galaxy** - `ansible-galaxy collection install` aus `requirements.yml`.
3. **builder** - liest die Anforderungen der installierten Collections (*Introspection*: ihre
   `requirements.txt` und `bindep.txt` oder die Dateien, die ihre `meta/execution-environment.yml`
   nennt), führt sie mit deinen zusammen und baut Wheels.
4. **final** - beginnt wieder bei *base*, kopiert die Collections und installiert die Wheels und
   Systempakete, dann richtet es `/runner`, den Benutzer und den Entrypoint ein.

Was eine Collection braucht, listest du also nicht auf: `ansible.utils` 6.1.1 nennt `netaddr`,
`jsonschema`, `textfsm`, `ttp` und `xmltodict` in seiner `requirements.txt`, und die Stufe
builder installiert sie. Systemanforderungen zählen nur ohne Profil: Eine bindep-Zeile wie
`gcc-c++ [doc test platform:rpm]` (ebenfalls in `ansible.utils`) ist für dessen Tests und bleibt
draußen.

Der Kontext hat je Runtime einen festen Namen: `Dockerfile` für Docker, `Containerfile` für
Podman. builder wählt die Runtime, die es findet - `podman`, wenn es im `PATH` liegt, sonst
`docker` -, deshalb schreibt der Control-Node des Labs `Dockerfile`; `--output-filename` wählt den
Namen selbst.

### Bauen und Ausführen im Lab

Der Control-Node hat keine Container-Runtime: `ansible-builder build` bricht dort mit `podman:
not installed, docker: not installed` ab. Das Lab teilt die Arbeit deshalb: `create` im
Control-Node, Bauen und Ausführen mit Docker auf dem Host. `compose.yaml` hat einen Service `ee`
mit dem Profil `ee` - `./lab.sh up` startet und baut ihn nicht -, und `./lab.sh` steuert ihn:

| Auf dem Host | Tut |
|---|---|
| `./lab.sh ee build` | `docker compose --profile ee build ee` aus `work/6.03/context`, bis zu drei Versuche |
| `./lab.sh ee run <Befehl>` | `docker compose run --rm` dieses Images mit `<Befehl>`, in dem Lab-Verzeichnis, in dem du bist |

Zwei Variablen lenken beide Befehle woandershin: `LAB_EE_CONTEXT` (der Kontext) und `LAB_EE_IMAGE`
(der Image-Name). Baue das Beispiel als eigenes Image, auf dem Host im Lab-Verzeichnis:

```bash
LAB_EE_CONTEXT=./work/l20/context LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee build
LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee run ansible-galaxy collection list ansible.utils
LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee run ansible localhost -m ansible.builtin.debug -a "msg={{ '10.1.2.0/24' | ansible.utils.ipaddr('size') }}"
LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee run id
```

Der erste Build lädt das Fedora-Image und jedes Paket; rechne mit zwei bis drei Minuten und etwa
einem halben Gigabyte. Der Filter antwortet `256` - `netaddr` kam mit der Collection. `id` zeigt,
wer drinnen läuft: deine Host-uid, deine Gruppe und Gruppe 0.

`./lab.sh ee run` fügt hinzu, was einem einfachen `docker run` des Images fehlt: das Lab-Netz (die
Targets beim Namen), das SSH-Schlüssel-Volume unter `/lab-keys`, das Lab-Verzeichnis unter `/lab`,
`ANSIBLE_CONFIG=/lab/ansible/ansible.cfg` - Inventar und Einstellungen sind also die des
Control-Nodes - und den Benutzer `LAB_UID:LAB_GID` mit der zusätzlichen Gruppe 0.
`docker image rm ansible-cis-lab/ee:l20` entfernt das Beispiel wieder.

### Benutzer, Pins und Änderungen, die niemand bestellt hat

**Der Benutzer.** Das `USER` des Images ist 1000, seine Gruppe 0. Ein Container, der mit einer
anderen uid startet, hat keinen Eintrag in `/etc/passwd`; der Entrypoint fügt einen hinzu, und der
Build hat `/etc/passwd` für Gruppe 0 beschreibbar gemacht. Als `--user 1000:1000` ohne Gruppe 0
gestartet, warnt der Entrypoint `EP_WARN: uid 1000 is missing from /etc/passwd, which is not
writable`, und `HOME` wird `/tmp`. Die meisten Befehle laufen trotzdem - `ssh` nicht: Es bricht mit
`No user exists for uid 1000` ab, und kein Target ist erreichbar. Deshalb fügt der
Compose-Service `group_add: ["0"]` hinzu.

**Die Pins.** `ansible_core` pinnt ansible-core, aber pip installiert seine Abhängigkeiten in der
neuesten Version. ansible-core 2.22.1 mit `cryptography` 51.0.0 gibt bei jedem Befehl
`CryptographyDeprecationWarning: DSA is deprecated` aus - führe `ansible --version` im
Beispiel-Image aus, und du siehst es. Der Control-Node pinnt `cryptography` deshalb in
`control/requirements.txt`; ein EE, das sich wie er verhalten soll, braucht denselben Pin.
Dasselbe gilt für Collections: Ohne `version` liefert Galaxy das neueste Release.

**Das Tag.** `latest` nennt den letzten Build, keinen Stand. Ein Image, das ein Team oder eine
Plattform nutzt, bekommt eine Version im Tag, und die Definition kommt neben die Playbooks ins
Git.

### Wo EEs laufen

- **AWX und Ansible Automation Platform** ziehen das EE, das ein Job-Template nennt, und führen den
  Job darin mit `ansible-runner` aus. Alles, was das Playbook vom Controller braucht -
  Collections, Python-Pakete, Plugins wie der Callback aus L19 - muss im Image sein (oder neben
  dem Playbook im Projekt).
- **ansible-navigator** ist das Kommandozeilenwerkzeug für EEs: `ansible-navigator run site.yml
  --eei <image>` startet das Image mit Podman oder Docker und hängt das Projekt ein. Es braucht
  ebenfalls eine Container-Runtime, deshalb nutzt das Lab stattdessen `./lab.sh ee run`.
- **CI** kann `docker run <image> ansible-playbook ...` wie jeden anderen Container ausführen. Das
  Image beendet die Frage "bei mir läuft es" für die Seite des Controllers.

Ein EE ist trotzdem ansible-core: Das Secret-Masking aus L12 und jede Deprecation der
Core-Version gelten darin genauso.

## CIS-Hintergrund

Keine Empfehlung des Benchmarks verlangt ein Execution Environment. Es gehört auf die andere Seite
der Arbeit: zum Werkzeug, das den Benchmark durchsetzt. Ein Audit-Report ist nur dann ein
Nachweis, wenn du sagen kannst, was ihn erzeugt hat - welches ansible-core, welche Collections,
welche Version der Rolle - und wenn sich der Lauf wiederholen lässt. Ein gepinntes EE plus der
Git-Tag der Rolle ist diese Aussage.

Für das Image gelten dieselben Lieferketten-Fragen wie in [L16](L16-package-signatures.de.md) für
Pakete: Woher kommt das Basis-Image, und wer hat es signiert? builder kann Image-Signaturen mit
Podman prüfen (`--container-policy signature_required`) und Collection-Signaturen von Galaxy
(`--galaxy-keyring`). Das Lab tut beides nicht; eine EE-Pipeline in Produktion sollte es.

## Plattformunterschiede

Ein EE hat zwei Arten von Plattformen: die, auf der es gebaut wird, und die Targets, die es
verwaltet.

| os_family | Als Basis-Image eines EE (ansible-builder 3.2) | Als Target eines EE |
|---|---|---|
| Debian | nicht unterstützt - kein `dnf` | wie vom Control-Node aus |
| RedHat | unterstützt; ansible-core 2.22 braucht Python 3.13 oder neuer - Fedora 44 hat 3.14.10, EL 10 hat 3.12 | wie vom Control-Node aus |
| Suse | nicht unterstützt - `zypper` | wie vom Control-Node aus |
| Alpine | nicht unterstützt - `apk` | braucht Python auf dem Target (0.02), wie vom Control-Node aus |
| Archlinux | nicht unterstützt - `pacman` | wie vom Control-Node aus |

Die Targets merken nicht, wo der Controller läuft: Sie sehen einen SSH-Login mit demselben
Schlüssel.

### In den Lab-Containern

Der Control-Node ist ein Container ohne Container-Runtime - Docker auf dem Host baut und startet
das EE, und der Container tritt dem Lab-Netz bei wie der Control-Node - gemessen auf WSL2 mit
Docker 29.9, ohne zusätzliche Einstellungen. Das Image von 6.03 belegt etwa 530 MB; der Build
braucht Internetzugang zur Fedora-Registry, zu PyPI und zu Galaxy.

## Stolperfallen

| Symptom | Ursache | Abhilfe |
|---|---|---|
| `podman: not installed, docker: not installed` | `ansible-builder build` im Control-Node | dort `ansible-builder create`, auf dem Host bauen |
| Der Build bricht bei `dnf` ab, oder ein Paketmanager fehlt | ein Basis-Image von Debian, Ubuntu oder Alpine | ein RPM-basiertes Image, oder `package_manager_path` für `microdnf` |
| ansible-core lässt sich in der Stufe base nicht installieren | das Python des Basis-Images ist älter als 3.13 | ein Basis-Image mit Python 3.13 oder neuer |
| `Invalid requirement: '=='` | `package_pip` mit Leerzeichen um `==` - der Wert wird in Wörter zerlegt | die Anforderung ohne Leerzeichen schreiben |
| `Failed to download collection tar ... Connection reset by peer` | ein Galaxy-Download brach ab | erneut bauen: der Layer-Cache behält die fertigen Stufen |
| `No user exists for uid ...` von `ssh` | Container mit einer uid außerhalb von Gruppe 0 gestartet | mit Gruppe 0 starten (`./lab.sh ee run` tut das) |
| Eine Warnung bei jedem `ansible`-Befehl im Image | eine ungepinnte indirekte Abhängigkeit (`cryptography`) | sie in `dependencies.python` pinnen |
| Das Image hat andere Collection-Versionen als erwartet | kein `version` in `galaxy` | jede Collection pinnen |

## Übungen

| Übung | Was diese Lektion vorbereitet |
|---|---|
| [6.03](../../exercises/stage6-beyond-the-benchmark/6.03-execution-environment/README.de.md) | die Definitionsdatei, `create` und der Build-Kontext, die Regeln für das Basis-Image, Pins, Bauen und Ausführen auf dem Host |

Starte eine Übung mit `lab start <id>`; `lab show <id>` zeigt ihre README.

## Selbstkontrolle

1. Warum braucht ein EE `ansible-runner`, obwohl du darin selbst `ansible-playbook` ausführst?

   <details><summary>Antwort</summary>

   AWX, Automation Platform und ansible-navigator rufen `ansible-playbook` nicht direkt auf: Sie
   starten das Image und übergeben den Job an `ansible-runner`, das Ansible ausführt und
   Ereignisse und Artefakte zurückmeldet. Die letzte Stufe von builder prüft, ob es installiert
   ist. Ein einfaches `docker run ... ansible-playbook` nutzt es nicht.

   </details>

2. Die Definition eines Kollegen nutzt `python:3.13-slim` als Basis-Image, das Image des
   Control-Nodes im Lab. Was passiert, und was würdest du ändern?

   <details><summary>Antwort</summary>

   Der Build scheitert: builder installiert Pakete mit `dnf` oder `microdnf`, und ein Image auf
   Debian-Basis hat keins von beiden. Nimm ein RPM-basiertes Image, dessen Python neu genug für das
   gepinnte ansible-core ist - für ansible-core 2.22 mindestens Python 3.13, z. B. Fedora 44.

   </details>

3. Du hast eine Collection-Version in `execution-environment.yml` geändert und `./lab.sh ee build`
   ausgeführt. Das Image hat noch die alte Version. Warum?

   <details><summary>Antwort</summary>

   Docker baut den Kontext, nicht die Definition. Ohne `ansible-builder create` nach der Änderung
   steht in `context/_build/requirements.yml` noch die alte Version - und der Layer-Cache nimmt
   die alte Stufe galaxy wieder. Führe `create` aus, dann baue.

   </details>

4. Deine Definition nennt nur `ansible.utils`, trotzdem ist `netaddr` im Image. Woher kommt es, und
   wie könntest du so ein Paket draußen halten?

   <details><summary>Antwort</summary>

   Aus der Introspection in der Stufe builder: `ansible.utils` nennt `netaddr` in seiner
   `requirements.txt`, und builder installiert die Anforderungen jeder Collection. Um eins
   draußen zu halten, listet `dependencies.exclude.python` es auf (oder `all_from_collections`
   eine ganze Collection) - dann scheitern die Plugins der Collection, die es brauchen.

   </details>

5. Dasselbe Image läuft mit `./lab.sh ee run` einwandfrei, erreicht mit `docker run --user
   1000:1000 ...` im Lab-Netz aber kein Target. Was fehlt?

   <details><summary>Antwort</summary>

   Gruppe 0. Der Entrypoint kann uid 1000 nicht in `/etc/passwd` eintragen, das nur Gruppe 0
   schreiben darf, und `ssh` startet ohne passwd-Eintrag nicht (`No user exists for uid 1000`).
   Ergänze `--group-add 0`, oder starte das Image als `1000:0`.

   </details>

## Weiterführendes

- Übung [6.03](../../exercises/stage6-beyond-the-benchmark/6.03-execution-environment/README.de.md) - den Control-Node des Labs als EE bauen.
- [L19 - Eigene Plugins](L19-own-plugins.de.md) - die Plugins, die ein EE zu AWX tragen muss.
- [L12 - Geheimnisse mit Ansible Vault](L12-secrets-with-ansible-vault.de.md) - das Masking, das in einem EE genauso wirkt.
- [Ansible-Builder-Dokumentation](https://docs.ansible.com/projects/builder/en/latest/) - die Definition mit Version 3, die CLI, Basis-Images, Abhängigkeiten von Collections.
- [Getting started with execution environments](https://docs.ansible.com/projects/ansible/latest/getting_started_ee/index.html) - EEs bauen und ausführen.
- [Ansible-Navigator-Dokumentation](https://docs.ansible.com/projects/navigator/) - Playbooks in einem EE ausführen.
- [Glossar](../GLOSSARY.de.md) - Begriffe dieser Lektion: ansible-builder, ansible-navigator, bindep, build context, execution environment
