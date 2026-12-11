# Fehlerbehebung

*[English](TROUBLESHOOTING.md)*

| Symptom | Ursache | Lösung |
|---|---|---|
| Ein systemd-Target beendet sich sofort / `Failed to mount cgroup` | cgroup-Setup deines Docker-Hosts | cgroup v2 nutzen (Standard in aktuellem Docker Desktop/WSL2). Ausweg pro Target in `compose.yaml`: `cgroup: host` und Volume `/sys/fs/cgroup:/sys/fs/cgroup:rw` |
| `rocky`/`alma` scheitern mit `Fatal glibc error: CPU does not support x86-64-v2/v3` | Enterprise Linux 10 braucht eine x86-64-v3-CPU | neuere CPU oder Basis-Image wechseln: `BASE_IMAGE=rockylinux/rockylinux:9` / `almalinux:9` (Build-Arg im Dockerfile) |
| `UNREACHABLE` direkt nach `./lab.sh up` | Targets booten noch / Schlüssel noch nicht installiert | 30 s warten; `./lab.sh logs debian`; im Target `systemctl status lab-keysync` |
| Alle Hosts `UNREACHABLE` nach einer Aufgabe | sshd- oder Firewall-Änderung hat dich ausgesperrt | `./lab.sh reset all` (oder den einzelnen Host), Playbook korrigieren, `validate` und Totmannschalter nutzen |
| `sshd -t` scheitert mit `Bad SSH2 KexAlgorithms` | ein älteres OpenSSH kennt `mlkem768x25519-sha256` nicht | aus der Liste entfernen (2.02 / Rollen-Defaults) - alle aktuellen Lab-Images unterstützen es |
| Viele Checks scheitern nur auf `alpine` | Python fehlt | nach jedem `reset alpine` und nach jedem `./lab.sh down` + `up` einmal Aufgabe 0.02 oder `lab solve 0.02` ausführen |
| Gelöste Aufgaben rückgängig, Python auf `alpine` weg nach `./lab.sh down` + `./lab.sh up` | `down` entfernt die Container; `up` legt aus den Images frische, nicht konforme Targets an - dein Fortschritt in `./.lab` bleibt und zeigt weiter *bestanden* | so gewollt; zum Anhalten ohne Zustandsverlust `./lab.sh pause` / `./lab.sh resume` nutzen. Nachholen: `lab solve 0.02 -y`, dann `lab solve <id> -y` für die Aufgaben, die du brauchst |
| `ansible.cfg` ignoriert, falsches Inventar | Lab liegt auf einem für alle beschreibbaren Mount (z. B. `/mnt/c` in WSL) | im Linux-Dateisystem klonen; `ANSIBLE_CONFIG` ist im Control Node ohnehin gesetzt |
| Dateien in `./work` gehören auf dem Host root | ohne `lab.sh` gestartet | mit `./lab.sh up` starten (setzt `LAB_UID`/`LAB_GID`) oder `LAB_UID=$(id -u) LAB_GID=$(id -g) docker compose up -d` |
| `lab check` meldet `/lab/.lab/progress: Permission denied`, oder Dateien in `./work` gehören auf dem Host einer großen UID wie `100999` | rootless Podman oder rootless Docker: die UIDs des Containers werden in deinen untergeordneten Bereich abgebildet (`/etc/subuid`) | rootless Podman: mit `./lab.sh` / `.\lab.ps1` starten (sie hängen `compose.podman.yaml` an) und die Besitzer einmal reparieren, siehe [INSTALL.de.md, Podman](../INSTALL.de.md#podman). Rootless Docker (ungetestet): `LAB_UID=0 LAB_GID=0 ./lab.sh up` - `learner` ist dann root des User-Namespace, also du auf dem Host |
| `package_facts` scheitert auf Fedora/openSUSE | `python3-rpm` fehlt | Image neu bauen (`./lab.sh destroy && ./lab.sh up`); auf openSUSE heißt das Paket evtl. anders (`python313-rpm`) |
| `Fedora 45` gewünscht | das Image-Tag ist `fedora:44`, solange 45 nicht veröffentlicht ist | `BASE_IMAGE` in `targets/fedora/Dockerfile` ändern |
| Image-Pull scheitert bei `archlinux:latest` auf arm64 | kein offizielles arm64-Arch-Image | auf Apple Silicon den Dienst `arch` entfernen oder ein arm64-Community-Image nutzen |
| `lab check` besteht die Zustandsprüfung, meldet aber *not idempotent* | dein Playbook meldet `changed` im `--check` | die als `changed` gelisteten Tasks ansehen; typisch: `command` ohne `changed_when`, `copy` mit Zeitstempeln, `password_hash` ohne Salt, `async` + `poll: 0` (siehe 4.08) |
| `[WARNING]: Module invocation had junk after the JSON data: ]3008;...` bei `async`-Tasks | eine Terminal-Escape-Sequenz (OSC 3008, systemds Shell-Kontext-Markierung) gerät in die Ausgabe des Hintergrund-Jobs | harmlos - das Ergebnis selbst wird korrekt gelesen; ignorieren |
| Uhr im Control Node weicht 1-2 h ab | Container läuft auf UTC | über `./lab.sh` / `.\lab.ps1` starten (erkennt die Zeitzone des Hosts; nicht unter Windows PowerShell 5.1, dort nimmt `lab.ps1` `UTC`) oder `LAB_TZ=Europe/Berlin` setzen (PowerShell: `$env:LAB_TZ = 'Europe/Berlin'`); dann `docker compose up -d --force-recreate control`. Targets nutzen absichtlich UTC |
| Docker-DNS im Target kaputt (`apt`/`dnf` lösen nicht auf) | `nft flush ruleset` oder neu gestarteter nftables-Dienst | `./lab.sh reset <host>`; siehe 4.07 |
| `No package matching '...' is available` auf `debian`/`ubuntu` | die Images enthalten keinen apt-Paketindex (`/var/lib/apt/lists` ist leer) | vor dem Installieren aktualisieren (`ansible.builtin.apt: update_cache: true`, `changed_when: false`). Vorsicht: `cache_valid_time` allein misst das Alter an der mtime von `/var/lib/apt/lists` und hält den leeren Index für frisch - die Musterlösungen suchen zuerst nach `*_Packages*`-Dateien |

## Nützliche Befehle

```bash
./lab.sh ps                         # Container-Status
./lab.sh logs rocky                 # Boot-Log eines Targets
docker compose exec rocky bash      # root-Shell im Target (umgeht SSH - nur zum Debuggen)
ansible targets -m ansible.builtin.raw -a 'uptime'   # geht auch ohne Python
ansible-playbook playbook.yml -vvv                   # ausführliche Verbindungsdetails
```
