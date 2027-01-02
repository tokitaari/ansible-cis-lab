# Container-Grenzen - was das Lab zeigen kann und was nicht

*[English](CONTAINER_LIMITS.md)*

Alle Targets teilen sich **einen Kernel - den deines Hosts**. Container isolieren
*Namespaces*, nicht den Kernel. Damit die meisten CIS-Kontrollen realistisch sind, laufen
die Targets `privileged` mit echtem Init-System. Das bringt Verantwortung mit sich: manche
Aktionen in einem Target ändern deinen Host.

## Regeln, die im ganzen Lab gelten

| Im Target niemals | Warum | Was die Aufgaben stattdessen tun |
|---|---|---|
| `modprobe -r`, `rmmod`, Module laden | Module gehören dem Host-Kernel | nur `/etc/modprobe.d` schreiben (2.03) |
| `sysctl -w kernel.*` / `fs.*`, `sysctl -p` auf solche Dateien | nicht namespaced → ändert den Host | nur persistieren; `reload: false` (2.04) |
| `auditd` starten, `auditctl`, `augenrules --load` | das Audit-Subsystem ist global | nur Regeln konfigurieren (3.04) |
| Uhr stellen (chrony/ntpd mit CAP_SYS_TIME) | ändert die Host-Uhr | nicht Teil der Aufgaben |
| `nft flush ruleset` | löscht Dockers DNS-Regeln im Container-Namespace | eigene Tabelle `inet cis_filter` (4.07) |

Die Inventarvariable `lab_in_container: true` (in `ansible/inventory/group_vars/all.yml`)
ist der Schalter, den die Musterlösungen nutzen. Derselbe Code erledigt auf echten VMs die
volle Arbeit.

## Welche CIS-Bereiche hier realistisch sind

| Bereich | Im Lab | Hinweis |
|---|---|---|
| Pakete, Dienste, cron, Banner | voll | |
| SSH, sudo, PAM, Passwortrichtlinie, Konten | voll | echte PAM-Stacks, echter sshd |
| Netzwerk-sysctls (`net.*`) | voll | pro Netzwerk-Namespace |
| Host-Firewall (nftables) | voll | im Netzwerk-Namespace des Containers |
| Dateirechte, AIDE | voll | AIDE scannt das Container-Dateisystem |
| Kernelmodule, sysctls zur Prozesshärtung | nur Konfiguration | Wirkung ist hostweit |
| auditd | nur Konfiguration | Wirkung ist hostweit |
| Getrennte Partitionen, Mount-Optionen | nicht möglich | braucht Blockgeräte / eine VM |
| Bootloader (GRUB-Passwort, Rechte) | nicht möglich | Container booten nicht über GRUB |
| SELinux / AppArmor im Enforcing | nicht möglich | das LSM gehört dem Host-Kernel |
| Zeitsynchronisation | nicht möglich | würde die Host-Uhr ändern |

## Nebenwirkungen, die dir auffallen könnten

- `systemd-sysctl.service` in den Targets wendet `/etc/sysctl.d` beim Containerstart an. Nach
  Aufgabe 2.04 gehören dazu die `kernel.*`-Werte aus `60-cis-kernel.conf` (ASLR=2,
  suid_dumpable=0, ptrace_scope=1). Das sind Härtungswerte und auf modernen Hosts meist schon
  Standard; wenn du das vermeiden willst, maskiere die Unit in den Target-Images
  (`systemctl mask systemd-sysctl.service` in `targets/common/bootstrap.sh`).
- Privilegierte Container sehen Host-Geräte. Nichts in den Aufgaben fasst sie an.
- Freier Platz: `df /` in einem Target zeigt das Overlay des Docker-Hosts, unter WSL2/Docker
  Desktop also die virtuelle Platte (VHDX, bis 1 TB), nicht das Windows-Laufwerk dahinter -
  ist dieses voll, scheitern Schreibzugriffe, obwohl `df` noch reichlich meldet (Thin
  Provisioning, siehe 5.02). `ansible_facts.mounts` hat für `/` gar keinen Eintrag (das Device
  `overlay` beginnt nicht mit `/`); `df -Pk /` nutzen. Den echten Platz auf dem Host prüfen
  (`docker system df`, freier Platz des Laufwerks mit der VHDX).

- rsyslog auf rocky und alma (Übung 4.09) gibt beim Start seine Capabilities mit libcap-ng ab,
  auch bei `rsyslogd -N1`, und bricht ab, wenn der Kernel das verweigert. Auf dem GitHub-Runner
  (Kernel 7.0) geschah das: `capng_apply=-4` (kein `CAP_SETPCAP` für das Bounding Set), Fehler
  -2455; unter WSL2 (Kernel 6.6) und auf fedora nicht. `global(libcapng.default="off")` beendete
  nur den Abbruch: Der Fehler wurde weiter protokolliert, und `rsyslogd -N1` endete weiter mit 1
  (gemessen auf dem Runner). Die Images von rocky und alma liefern deshalb
  `/etc/rsyslog.d/00-lab-container.conf` mit `global(libcapng.enable="off")`: rsyslog behält die
  Capabilities seiner Unit und versucht nicht, welche abzugeben. Kopiere die Datei nicht auf
  andere Familien - ein rsyslog ohne libcap-ng lehnt die Option ab.
- OpenSCAP (6.04, 6.05) wertet hier nur einen Teil eines CIS-Profils aus: Regeln, die ein Kernel-Paket
  oder eine echte Maschine brauchen, sind `notapplicable`, z. B. jede SSH-Regel (debian: 160 von 427
  Regeln ausgewertet). Auf rocky werten die Inhalte aus dem Paket gar keine Regel aus. Lektion
  [L21](lessons/L21-scanning-with-openscap.de.md) erklärt beides.

## Das volle Bild?

Die Rollen laufen unverändert auf VMs: setze in deinem eigenen Inventar
`lab_in_container: false`, und die geschützten Tasks (Module entladen, globale sysctls,
auditd-Dienst) werden aktiv. Eine Vagrant/libvirt- oder Cloud-VM pro Distribution ist der
natürliche nächste Schritt nach dem Lab.
Lektion [L17](lessons/L17-what-containers-cannot-show.de.md) erklärt, was die vier oben als
*nicht möglich* markierten Bereiche in den Targets melden und was sie auf einer VM brauchen.
