# 6.03 - Execution Environment: der Control-Node als Image: Erklärung

### Was der Check prüft
`lab check 6.03` führt `check.sh` im Control-Node aus. Docker-Images sieht er von dort nicht,
also vergleicht er drei Dateien mit dem Control-Node selbst - die Sollwerte werden dort
abgelesen, nicht in den Check geschrieben. Danach führt `lab` das `site.yml` einmal mit `--check`
im Control-Node aus (`idempotency: true`; `localhost` zählt nicht).

1. **Die Definition** (`execution-environment.yml` oder `.yaml`): `version: 3`; ein Basis-Image,
   dessen Name Fedora, CentOS, Rocky, AlmaLinux, UBI oder ein Automation-Platform-Image nennt;
   `dependencies.ansible_core.package_pip` genau `ansible-core==<Version dieses Control-Nodes>`;
   `dependencies.galaxy` (inline, als mehrzeiliger String oder als Datei neben der Definition)
   nennt `ansible.posix` und `community.general` mit den Versionen aus dem ersten
   Collection-Pfad von `ansible-galaxy collection list`; `dependencies.python` (Liste oder Datei)
   pinnt `cryptography` einmal, auf die installierte Version.
2. **Der Build-Kontext:** `context/Dockerfile` oder `context/Containerfile` ist neuer als die
   Definition, und sein `ARG ANSIBLE_INSTALL_REFS` enthält den Core-Pin.
3. **Der Lauf:** `ee-run.json` ist neuer als diese Datei; sein Controller ist nicht die
   Distribution des Control-Nodes (Debian); `controller_core` und beide Collection-Versionen sind
   die des Control-Nodes; jedes Target des Inventars hat Facts.

Nicht geprüft: das Image selbst (nur sein Report), `ansible_runner` und die `system`-Liste (ohne
sie scheitert der Build, siehe unten), die Python-Version des Basis-Images (ansible-core lässt
sich ohne 3.13 nicht installieren). Gemessen mit der Musterlösung: der Check ~15 s,
`tools/run-solutions.sh 6.03` 68-73 s auf WSL2 (mit Reset, 0.02, zwei Host-Schritten von 13-17 s
aus dem Layer-Cache).

### So funktioniert es

#### Zwei Hälften: `create` im Control-Node, `build` auf dem Host
`ansible-builder build` führt `create` aus und danach eine Container-Runtime. Im Control-Node
bricht es mit `podman: not installed, docker: not installed` ab. `ansible-builder create` braucht
keine Runtime (0,7-0,9 s gemessen): Es schreibt den Build-Kontext - `Dockerfile`, `_build/` mit
`requirements.yml`, `requirements.txt`, `bindep.txt` und den Skripten, die während des Builds
laufen. Docker auf dem Host baut dieses Verzeichnis; `./lab.sh ee build` ist `docker compose
--profile ee build ee`, und der Compose-Service `ee` zeigt auf `work/6.03/context`. Der
Dateiname folgt der Runtime, an die builder glaubt: `podman`, wenn `podman` im `PATH` liegt,
sonst `docker` - der Control-Node schreibt also `Dockerfile`, ein Rechner mit Podman
`Containerfile`; `--output-filename` legt ihn fest.

#### Vier Stufen
Das `Dockerfile` hat vier Stufen. *base* installiert Python, pip (`ensurepip`), ansible-core und
ansible-runner; *galaxy* installiert die Collections; *builder* sammelt die Python- und
Systemanforderungen deiner Definition und der Collections und baut Wheels; *final* installiert
sie auf *base*, macht `/etc/passwd` für die Gruppe beschreibbar, legt `/runner` an und setzt
`USER 1000` und den Entrypoint `/opt/builder/bin/entrypoint dumb-init`. Gemessen: 160 s ohne
Cache; je Schritt (ein anderer Build) dauerten am längsten `dnf install python3` (18 s), die
Collection-Installation (24 s), der Wheel-Build (22 s) und die Installation in *final* (24 s).
Das Image ist 529 MB groß, davon 204 MB die Fedora-Schicht.

#### Warum Fedora 44
builder unterstützt nur RPM-Images mit `dnf` oder `microdnf`. ansible-core 2.22 verlangt auf dem
Controller Python 3.13 oder neuer (`Requires-Python: >=3.13`); EL-10-Images bringen 3.12 mit.
Fedora 44 hat Python 3.14.10 und ist das Release des Fedora-Targets im Lab, die beiden ziehen
also gemeinsam auf Fedora 45 um. Das Image enthält keinen SSH-Client: `openssh-clients
[platform:rpm]` in `system` fügt ihn hinzu (OpenSSH 10.2p1 gemessen).

#### Der Benutzer im Image
Das Image läuft als uid 1000, Gruppe 0. `./lab.sh ee run` startet es als dein
`LAB_UID:LAB_GID`, damit `ee-run.json` dir gehört, plus der Zusatzgruppe 0 (`group_add`). Ohne
diese Gruppe kann der Entrypoint `/etc/passwd` nicht schreiben (`EP_WARN: uid 1000 is missing
from /etc/passwd`), `HOME` wird `/tmp`, und `ssh` startet nicht: jedes Target `UNREACHABLE` mit
`No user exists for uid 1000` (gemessen). Der Lauf hängt außerdem das Lab-Verzeichnis unter
`/lab` und das Schlüssel-Volume unter `/lab-keys` ein und setzt `ANSIBLE_CONFIG` - Inventar,
Schlüssel und `ansible.cfg` sind die des Control-Nodes.

#### Die Pins
pip installiert ansible-core mit seinen Abhängigkeiten; ohne Pin nimmt es das neueste
`cryptography`. Mit 51.0.0 gibt jeder `ansible`-Aufruf von ansible-core 2.22.1
`CryptographyDeprecationWarning: DSA is deprecated` aus (gemessen); der Control-Node pinnt seit
dieser Übung 50.0.2. Der Pin in `dependencies.python` erreicht das fertige Image, aber die Stufe
*galaxy* läuft noch auf *base* mit 51.0.0 - die Warnung bleibt im Build-Log. Collections ohne
Version kommen als neuestes Release von Galaxy, und das kann ein anderes sein als im
Control-Node.

### Hinweise je Familie

Das Image führt auf allen acht Targets dasselbe Play aus; gelesen werden nur Facts, die Familien
unterscheiden sich also nur darin, was sie melden (gemessen):

| os_family | Hosts | Vom Lauf im Image gemeldet |
|---|---|---|
| Debian | debian, ubuntu | Debian 13.8, Ubuntu 26.04 |
| RedHat | rocky, alma, fedora | Rocky 10.3, AlmaLinux 10.3, Fedora 44 |
| Suse | opensuse | openSUSE Leap 16.0 |
| Alpine | alpine | Alpine 3.24.4 - erst nach 0.02; ohne Python scheitert das Sammeln der Facts, und der Report sagt `unreachable` |
| Archlinux | arch | Archlinux mit einer Build-Nummer als Version (`20261129.0.632636`) |

### Stolperfallen und gemessene Fakten

| Symptom | Ursache | Abhilfe |
|---|---|---|
| `podman: not installed, docker: not installed` | `ansible-builder build` im Control-Node | dort `create`, auf dem Host `./lab.sh ee build` |
| `no ./work/6.03/context/Dockerfile` | `create` nicht ausgeführt oder anderswo | `ansible-builder create` in `/lab/work/6.03` |
| `Invalid requirement: '=='` im Build | `package_pip: ansible-core == 2.22.1` - der Wert wird in Wörter zerlegt | keine Leerzeichen |
| `Failed to download collection tar ... Connection reset by peer` | ein Galaxy-Download brach ab | `./lab.sh ee build` versucht es dreimal; erneut ausführen |
| Jedes Target `UNREACHABLE`, `No user exists for uid 1000` | das Image lief ohne Gruppe 0 (`docker run --user`) | `./lab.sh ee run`, oder `--group-add 0` |
| `CryptographyDeprecationWarning: DSA is deprecated` bei jedem Lauf | `cryptography` 51 im Image | die Version des Control-Nodes pinnen |
| Die Warnung nur im Build-Log | die Stufe *galaxy* nutzt *base*, vor dem Pin | harmlos; Bonus: ein `append_base`-Schritt |
| Check: `the controller was 'Debian ...'` | `site.yml` lief im Control-Node | `./lab.sh ee run` auf dem Host |
| Check: `... is older than ...` | ein Schritt nach einer Änderung fehlt | `create`, `ee build`, `ee run` - in dieser Reihenfolge |
| ansible-lint auf einer Definition mit `version: 7`: `$.dependencies.galaxy ... is not of type 'string'` | das Schema hat Alternativen und meldet den falschen Zweig | die Meldung als "die Datei passt nicht zum Schema" lesen |

### Praxis-Hinweise
- AWX und Ansible Automation Platform führen jeden Job in einem EE aus: Das Image, nicht der
  Controller-Host, entscheidet über ansible-core, Collections und Python-Pakete. Ein Plugin wie
  der Callback aus 6.02 muss im Image oder neben dem Playbook liegen.
- Pinne alles, worauf du dich verlässt, auch indirekte Python-Pakete, die etwas ausgeben oder
  kaputtgehen, und baue mit Absicht neu: Ein ungepinnter Rebuild ist ein neuer Control-Node.
- Versieh Images mit einer Version (`ee:2026.12.1`) und halte die Definition in Git; `latest`
  sagt niemandem, welcher Lauf welches Ansible hatte.
- Red Hat veröffentlicht unterstützte EEs (`ee-minimal`, `ee-supported`) als Basis-Images; sie
  brauchen einen Registry-Login und nutzen `microdnf` (`options.package_manager_path`).
- `ansible-navigator run --eei <image>` führt Playbooks auf einer Workstation mit Podman oder
  Docker in einem EE aus und ist das Werkzeug, das die builder-Doku zu EEs nennt; das
  `./lab.sh ee run` des Labs erledigt dieselbe Aufgabe mit Compose.

### Weiterführend
- Lektion [L20 - Execution Environments](../../../docs/lessons/L20-execution-environments.de.md): was ein EE enthält, die Definitionsdatei, die Stufen, der Build und der Lauf - die Konzepte vor dieser Übung.
- Übung [6.02 - Eigene Plugins](../6.02-own-plugins/README.de.md): der Callback, den der Bonus ins Image bringt.
- [Ansible-Builder-Dokumentation](https://docs.ansible.com/projects/builder/en/latest/) - die Definition mit Version 3, `create` und `build`, Anforderungen an das Basis-Image.
- [Getting started with execution environments](https://docs.ansible.com/projects/ansible/latest/getting_started_ee/index.html) - ein EE bauen und ausführen.

## Musterlösung

Anzeigen mit `lab solution 6.03`, anwenden mit `lab solve 6.03`: Es führt `ansible-builder
create` mit der Musterdefinition nach `/lab/work/6.03/context` aus und gibt die zwei
Host-Befehle aus; Build und Lauf auf dem Host. Auf den Targets ändert es nichts.
