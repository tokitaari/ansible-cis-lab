# L17 - Was die Container nicht zeigen: Partitionen, MAC, Bootloader und Zeit

*[English](L17-what-containers-cannot-show.md)*

| Übungen | CIS-Abschnitte | Lesezeit | Baut auf |
|---|---|---|---|
| - | 1.1.2, 1.3, 1.4, 2.3 | ~30 Min. | L01, L04, L05, L10, L14 |

Vier Bereiche jedes Linux-Benchmarks haben in diesem Lab keine Übung: eigene Partitionen und
Mount-Optionen, Mandatory Access Control, der Bootloader und die Zeitsynchronisation. Jeder gehört
zu etwas, das ein Container nicht besitzt - den Platten, dem Kernel, dem Startvorgang oder der
Uhr. Diese Lektion zeigt, was die Targets über diese Bereiche melden, warum die Antworten von
deinem Host stammen und nicht vom Target, was die Controls auf einer echten Maschine verlangen und
wie eine Rolle mit einem Control umgeht, das dort nicht laufen kann, wo sie getestet wird.

## Lernziele

Nach dieser Lektion kannst du ...

- [ ] erklären, warum ein Container Kernel, Boot-Optionen, Sicherheitsmodule und Uhr des Hosts meldet
- [ ] Mount-Optionen aus der Mount-Tabelle des Kernels lesen statt aus `ansible_facts.mounts`, und sagen, welche Mounts die Facts weglassen
- [ ] beschreiben, was `ansible.posix.mount` in den States `present`, `mounted`, `remounted` und `ephemeral` tut, und warum eine Partition bei der Installation entschieden wird
- [ ] an den Facts und an `/sys/kernel/security/lsm` erkennen, welches Sicherheitsmodul aktiv ist, und wissen, was die beiden Facts wirklich prüfen
- [ ] die Teile eines Bootloader-Passworts nennen: den PBKDF2-Hash, den Superuser, `--unrestricted` und die Dateirechte
- [ ] erklären, warum ein Zeitdienst nicht in einem privilegierten Container laufen darf, und wie eine Rolle ein Control mit Grund als nicht anwendbar markiert

## Theorie

### Ein Kernel, viele Userlands

Ein Container ist eine Gruppe von Prozessen mit eigener Sicht auf Dateisystem, Netz und
Prozessliste - der Kernel darunter ist aber der des Hosts. Alles, was dem Kernel gehört, ist
geteilt: die geladenen Module (L05), das Sicherheitsmodul, die Kommandozeile, mit der der Kernel
gestartet wurde, und die Uhr. Die Facts sagen das deutlich:

```yaml
- name: Ask the targets where they run
  hosts: targets
  gather_facts: true
  tasks:
    - name: Show what the facts say about the platform
      ansible.builtin.debug:
        msg:
          - "virtualization: {{ ansible_facts.virtualization_type }} / {{ ansible_facts.virtualization_role }}"
          - "kernel: {{ ansible_facts.kernel }}"
          - "boot options: {{ ansible_facts.cmdline | list | sort | join(' ') }}"
```

Alle acht Targets melden `docker / guest`, und alle acht melden denselben Kernel und dieselben
Boot-Optionen - unter WSL2 den Kernel `6.6.87.2-microsoft-standard-WSL2` mit Optionen wie
`initrd`, `WSL_ROOT_INIT` und `hv_utils.timesync_implicit` (gemessen mit ansible-core 2.22.1). Ein
debian-Userland auf einem Microsoft-Kernel: Da spricht der Host. Auf einem echten Server gibt
dasselbe Play den eigenen Kernel des Servers aus und Optionen wie `BOOT_IMAGE`, `root` und `ro`,
die von seinem Bootloader kommen.

`systemd-detect-virt` nennt es womöglich anders: Unter WSL2 gab es in den sieben systemd-Targets
`wsl` aus, nicht `docker`. Beide sind sich in dem einig, was hier zählt - die Targets haben keinen
eigenen Kernel.

### Partitionen und Mount-Optionen

Eine Partition ist ein Blockgerät mit eigenem Dateisystem; eine Mount-Option ist ein Schalter, den
der Kernel auf jede Datei dieses Mounts anwendet. Die Benchmarks verlangen beides: eigene
Dateisysteme für `/tmp`, `/var` und die Verzeichnisse darunter sowie `/home`, damit ein volles
Dateisystem nicht die anderen anhält; und die Optionen `nodev` (Gerätedateien werden ignoriert),
`nosuid` (Set-User-ID-Bits werden ignoriert) und `noexec` (Programme lassen sich von dort nicht
starten) überall, wo Benutzer schreiben können - `/tmp`, `/var/tmp`, `/dev/shm` und, mit `nodev`,
`/home`.

Ein Audit der Optionen braucht die *wirksamen* Optionen, und die stehen in der Mount-Tabelle des
Kernels. Die Facts wirken wie die naheliegende Quelle, aber `ansible_facts.mounts` listet nur
Mounts, deren Gerät mit `/` beginnt (oder `\`, oder die `:/` enthalten wie ein NFS-Export). Ein
`tmpfs` hat das Gerät `tmpfs`, die Container-Wurzel `overlay` (L14), also steht keins von beiden in
der Liste - auch auf einem echten Host: Auf einer Test-VM listeten die Facts `/` auf `/dev/vda` und
ließen `/dev/shm` weg. Lies die Tabelle selbst:

```yaml
- name: Compare mount facts with the kernel's mount table
  hosts: targets
  gather_facts: true
  vars:
    lesson17_paths: [/tmp, /var/tmp, /home, /dev/shm]
  tasks:
    - name: Read the mount table of the host
      ansible.builtin.slurp:
        src: /proc/self/mounts
      register: lesson17_table

    - name: Show each path in the facts and in the mount table
      vars:
        lesson17_rows: "{{ (lesson17_table.content | b64decode).splitlines() | map('split') | list }}"
      ansible.builtin.debug:
        msg: >-
          {{ item }}: facts {{ ansible_facts.mounts | selectattr('mount', 'equalto', item)
          | map(attribute='options') | first | default('-') }} /
          kernel {{ lesson17_rows | selectattr(1, 'equalto', item) | map(attribute=3) | last | default('-') }}
      loop: "{{ lesson17_paths }}"
```

Jede Zeile von `/proc/self/mounts` besteht aus Gerät, Mountpunkt, Typ, Optionen und zwei Zahlen;
`split` macht eine Liste daraus, `selectattr(1, ...)` wählt nach Mountpunkt und
`map(attribute=3)` nimmt die Optionen. `last` ist wichtig: Ein späterer Mount auf denselben Punkt
verdeckt den früheren. (`findmnt` fehlt auf alpine und opensuse.)

Was die Targets zeigen (gemessen): Die Facts-Spalte ist bei jedem Pfad `-`. In der Kernel-Spalte
ist `/dev/shm` auf allen acht Dockers eigenes `tmpfs` mit `nosuid,nodev,noexec` - gesetzt von der
Container-Runtime, nicht von der Distribution. `/tmp` ist auf debian, ubuntu, fedora, opensuse und
arch ein `tmpfs` mit `nosuid,nodev` (ohne `noexec`), eingehängt von systemds `tmp.mount`; auf rocky
und alma ist die Unit deaktiviert und auf alpine gibt es kein systemd, dort ist `/tmp` ein
Verzeichnis auf der Wurzel. `/var/tmp` und `/home` sind nirgends eigene Mounts. Debian 13 hat ein
`tmpfs` als `/tmp` zum Standard für neue Systeme gemacht, dieser Teil des Bildes ist also auch das,
was ein echter debian-Host zeigt.

### Mount-Optionen mit Ansible ändern

`ansible.posix.mount` verwaltet beide Hälften eines Mounts - die Zeile in `/etc/fstab` und das
eingehängte Dateisystem - und sein `state` sagt, welche:

| `state` | fstab | eingehängtes Dateisystem |
|---|---|---|
| `present` | schreibt die Zeile | unberührt |
| `mounted` | schreibt die Zeile | hängt es ein, oder hängt es neu ein, wenn sich die Zeile geändert hat |
| `remounted` | unberührt (die Zeile muss existieren) | hängt neu ein, mit `opts`, falls angegeben |
| `ephemeral` | ignoriert | hängt es ein oder neu ein, ohne fstab-Zeile |
| `unmounted` | unberührt | hängt es aus |
| `absent` | entfernt die Zeile | hängt es aus und entfernt den Mountpunkt |
| `absent_from_fstab` | entfernt die Zeile | unberührt |

Das Modul hat einen Parameter `fstab`, der es auf eine andere Datei richtet. So siehst du es im
Lab gefahrlos arbeiten - nichts wird eingehängt, und nichts liest die Datei. Speichere das Play als
`fstab.yml`:

```yaml
- name: Write mount options into a scratch fstab
  hosts: targets
  gather_facts: false
  tasks:
    - name: Describe /var/tmp in a file that nothing reads
      ansible.posix.mount:
        path: /var/tmp
        src: tmpfs
        fstype: tmpfs
        opts: nodev,nosuid,noexec
        state: present
        fstab: /tmp/lesson17.fstab
```

```bash
ansible-playbook fstab.yml --check --diff
ansible targets -m ansible.builtin.command -a "ls -l /tmp/lesson17.fstab"
ansible-playbook fstab.yml
ansible-playbook fstab.yml
ansible targets -m ansible.builtin.file -a "path=/tmp/lesson17.fstab state=absent"
```

Zwei Überraschungen in den ersten beiden Zeilen (gemessen mit ansible.posix 2.2.2 auf allen acht
Targets): `--check` meldet `changed` und *legt* die Datei an, leer, und `--diff` gibt nichts aus -
das Modul unterstützt keinen Diff. Der echte Lauf schreibt `tmpfs /var/tmp tmpfs
nodev,nosuid,noexec 0 0`, der zweite Lauf meldet `ok`, und die letzte Zeile entfernt die
Wegwerfdatei.

Auf einem echten Host sind die Optionen nur die Hälfte des Controls: Eine eigene Partition wird bei
der Installation entschieden (Kickstart, Preseed, AutoYaST oder das Layout eines Cloud-Images),
und `/var` später zu verschieben heißt, Daten in einem Wartungsfenster zu kopieren. Und `noexec`
bricht Installer und Paketskripte, die aus `/tmp` oder `/var/tmp` laufen - rolle es zuerst mit
einem Canary aus (L14).

### Mandatory Access Control: SELinux und AppArmor

Dateirechte lassen den Eigentümer einer Datei entscheiden, wer sie benutzen darf (Discretionary
Access Control). Ein System für **Mandatory Access Control** (MAC) fügt Regeln hinzu, die kein
Eigentümer ändern kann, nicht einmal root: Ein Webserver darf seine Inhalte lesen und sonst nichts,
egal was die Dateirechte sagen. Unter Linux ist das ein **Linux Security Module** (LSM) im
Kernel: SELinux versieht jede Datei und jeden Prozess mit einem Label und schreibt Regeln zwischen
Labels; AppArmor schränkt Programme nach Pfaden in Profilen ein. Der Kernel listet die aktiven
Module in `/sys/kernel/security/lsm`, und die Facts haben für jedes der beiden Systeme einen
Eintrag:

```yaml
- name: Ask which access control the kernel enforces
  hosts: targets
  gather_facts: true
  tasks:
    - name: Read the list of active security modules
      ansible.builtin.slurp:
        src: /sys/kernel/security/lsm
      register: lesson17_lsm
      failed_when: false

    - name: Show the facts and the kernel's list
      ansible.builtin.debug:
        msg:
          - "selinux fact: {{ ansible_facts.selinux.status }}"
          - "apparmor fact: {{ ansible_facts.apparmor.status }}"
          - "active LSMs: {{ (lesson17_lsm.content | default('') | b64decode) or 'not readable' }}"
```

Im Lab ist die Liste `not readable`: Das Security-Dateisystem ist in den Containern nicht
eingehängt. Die Facts lohnen genaues Lesen, denn ihre Namen versprechen mehr, als sie prüfen:

- `apparmor.status` ist `enabled`, wenn das Verzeichnis `/sys/kernel/security/apparmor`
  existiert - und sonst nichts. Es sagt nicht, ob auch nur ein Profil geladen ist oder
  durchgesetzt wird.
- `selinux.status` kommt aus der C-Bibliothek `libselinux`, die Ansible direkt lädt. Wo die
  Bibliothek installiert ist, antworten die Targets `disabled` (debian, ubuntu, rocky, alma, fedora,
  opensuse); wo sie fehlt, antworten sie `Missing selinux Python library` (arch, alpine) - die
  Meldung nennt eine Python-Bibliothek, es fehlt aber die Shared Library. Auf einem SELinux-Host
  enthält der Eintrag außerdem `mode`, `config_mode` und `policyvers`.

Für die Konfiguration setzt `ansible.posix.selinux` Policy und Modus in `/etc/selinux/config` und
meldet `reboot_required`, wenn die Änderung einen Neustart braucht - immer der Fall zwischen
`disabled` und den beiden anderen Modi: Der Kernel entscheidet beim Start, ob SELinux überhaupt
läuft, und die Rückkehr aus `disabled` heißt, das Dateisystem neu zu labeln.
`ansible.posix.seboolean` schaltet Policy-Booleans, und `community.general.sefcontext` fügt Regeln
für Dateikontexte hinzu. AppArmor hat kein Modul in `ansible.posix` oder `community.general`: Seine
Profile sind Dateien in `/etc/apparmor.d/`, geladen mit `apparmor_parser`. Der übliche Weg ist für
beide derselbe: erst Permissive (SELinux) bzw. Complain-Modus (AppArmor), die Ablehnungen im
Audit-Log lesen, die Policy anpassen, dann durchsetzen.

### Der Bootloader

Wer an der Konsole sitzt - oder an einer virtuellen Konsole -, kann die Kernel-Kommandozeile vor
dem Start ändern: `init=/bin/sh` gibt eine root-Shell ohne Passwort, `selinux=0` oder
`apparmor=0` startet das System ohne seine MAC. Ein Bootloader-Passwort verhindert das Ändern. Bei
GRUB hat es vier Teile:

- einen **Superuser** (`set superusers=...`) und eine Passwortzeile `password_pbkdf2 <user> <hash>`;
  der Hash kommt von `grub-mkpasswd-pbkdf2` (`grub2-mkpasswd-pbkdf2` in der Red-Hat-Familie) und
  beginnt mit `grub.pbkdf2.sha512.`. Er ist ein Geheimnis wie ein Passwort-Hash: Bewahre ihn in
  einem Vault auf (L12) und gib ihn nie im Log aus.
- **`--unrestricted`** an den Menüeinträgen, sonst wartet jeder normale Start auf das Passwort. Das
  übliche Ziel ist "Ändern braucht das Passwort, Starten nicht".
- die **Dateien**: die von Hand gepflegten Teile (`/etc/default/grub`, `/etc/grub.d/`, in der
  Red-Hat-Familie `user.cfg`) und die erzeugte `grub.cfg`, nur für root lesbar. `grub.cfg` wird mit
  dem Werkzeug der Familie neu erzeugt (`update-grub`, `grub2-mkconfig`), also ändert ein Task die
  Quellen und ein Handler erzeugt neu.
- einen **Test** an einer Konsole: Eine kaputte Passwortzeile sperrt dich aus dem Menü aus, dem
  einen Ort, den du im Notfall brauchst.

Die Red-Hat-Familie packt den ersten Teil in einen Befehl: `grub2-setpassword` schreibt den Hash
nach `/boot/grub2/user.cfg`, das `grub.cfg` einliest. Eine Rolle kann diese Datei auch selbst aus
einer Vault-Variablen schreiben. Im Lab gibt es nichts zu schützen:

```yaml
- name: Look for a bootloader configuration
  hosts: targets
  gather_facts: false
  tasks:
    - name: Check the usual GRUB files
      ansible.builtin.stat:
        path: "{{ item }}"
      loop: [/boot/grub/grub.cfg, /boot/grub2/grub.cfg, /boot/grub2/user.cfg, /etc/default/grub]
      register: lesson17_boot

    - name: Show which of them exist
      ansible.builtin.debug:
        msg: "{{ lesson17_boot.results | selectattr('stat.exists') | map(attribute='item') | list }}"
```

Die Liste ist auf allen acht Targets leer: `/boot` ist auf sechs von ihnen ein leeres Verzeichnis
und fehlt auf alma und alpine, und kein GRUB-Werkzeug ist installiert. Einen Container startet die
Runtime, nicht ein Bootloader.

### Zeitsynchronisation

Logs mehrerer Hosts lassen sich nur ordnen, wenn die Uhren übereinstimmen; Kerberos,
TLS-Zertifikate und Einmalpasswörter scheitern, wenn sie es nicht tun. Die Benchmarks wollen genau
einen Zeitdienst, konfiguriert mit den Servern der Organisation - chrony, systemd-timesyncd oder
einen anderen, aber nicht zwei, die um die Uhr streiten. chrony kann seine Server zusätzlich mit
**NTS** (Network Time Security) authentifizieren, sodass ein gefälschter Server die Uhr nicht
verstellen kann; Ubuntu schaltet es seit 25.10 standardmäßig ein.

Die Uhr zu stellen braucht die Capability `CAP_SYS_TIME`, und die Uhr gehört dem Kernel - eine für
den Host und alle seine Container. Ein privilegierter Container hat jede Capability (`CapEff` der
Targets ist `000001ffffffffff`), also würde ein Zeitdienst in einem Target die Uhr deines Hosts
stellen. Die Units wissen das: `systemd-timesyncd.service` trägt
`ConditionVirtualization=!container` und überspringt sich in einem Container. Sieh nach, was die
Targets haben:

```yaml
- name: Find the time synchronisation services
  hosts: targets
  gather_facts: false
  tasks:
    - name: Collect the service list
      ansible.builtin.service_facts:

    - name: Show the time services and their state
      ansible.builtin.debug:
        msg: "{{ item.name }}: {{ item.state }}, {{ item.status | default('-') }}"
      loop: "{{ ansible_facts.services.values() | selectattr('name', 'search', 'chrony|timesync|ntp') | list }}"
```

Gemessen: Kein Target hat chrony. fedora und arch haben die Unit von systemd-timesyncd (auf fedora
deaktiviert, auf arch aktiviert), und auf beiden ist sie inaktiv, weil ihre Bedingung scheiterte.
alpine listet BusyBox' `ntpd`, gestoppt - OpenRC-Dienste haben keinen Schlüssel `status`, daher das
`default`. Die übrigen Hosts zeigen nichts, und der Task überspringt sie. Trotzdem sagt
`timedatectl` auf jedem systemd-Target `NTPSynchronized=yes`: Der Schalter gehört dem Kernel, er
meldet also die Synchronisation des Hosts (unter WSL2 den Hyper-V-Zeitdienst).

Eine Rolle für 2.3 kann ihre eigentliche Arbeit im Lab trotzdem tun: das Paket installieren, die
Konfiguration schreiben (`pool`- oder `server`-Zeilen, bei chrony den Benutzer, zu dem er wechselt)
und den Dienst in Ruhe lassen, wenn `lab_in_container` wahr ist - dieselbe Aufteilung wie in 2.04
und 3.04.

### Eine Rolle, die ihre Grenzen kennt

Die Beispiele oben zeigen zwei Wege, auf denen eine Rolle herausfindet, wo sie läuft:

- ein **expliziter Schalter** wie `lab_in_container`, gesetzt im Inventar (L05). Er ist eine
  Entscheidung, die jemand getroffen hat und prüfen kann, und er ist auf jedem Host der Gruppe
  gleich.
- eine **Erkennung** aus den Facts, `ansible_facts.virtualization_type in ['docker', 'podman',
  'container', 'lxc']`. Sie braucht keine Änderung am Inventar, verlässt sich aber auf eine
  Heuristik, und die Werte unterscheiden sich zwischen Runtimes.

ComplianceAsCode, das Projekt hinter dem SCAP Security Guide, nimmt den zweiten Weg: Regeln, die
nur auf einer echten Maschine Sinn ergeben, tragen eine Plattformprüfung. `machine` sucht nach
`/.dockerenv` und `/run/.containerenv`; das viel häufigere `system_with_kernel` sucht nach einem
installierten Kernel-Paket. Im Profil CIS Level 1 Server für Debian 13 hängen 7 von 427 Regeln an der
ersten und 228 an der zweiten (gemessen auf dem Commit im Control-Node). Die übrigen werden auch im
Container ausgewertet. Ein Scan, in dem *keine* Regel ausgewertet wird, hat eine andere Ursache: Die
Inhalte sind für ein anderes Betriebssystem gemacht. L21 erklärt beides, und Übung 6.04 zeigt es.

So oder so verschwindet das Control nicht: Es wird *mit Grund* als nicht anwendbar gemeldet (L10),
die geschützten Tasks bleiben in der Rolle und werden dort getestet, wo sie laufen können - auf
einer VM je Familie, gesteuert von einem Molecule-Szenario (L18). Ein Bericht, der 1.1.2, 1.3, 1.4
und 2.3 stillschweigend weglässt, sieht besser aus, als der Host ist.

## CIS-Hintergrund

Die vier Bereiche stehen in den Abschnitten 1 und 2 der Benchmarks
([der Control-Katalog](../../cis-catalogue/controls.yml): 1.1.2, 1.3, 1.4, 2.3, alle mit
`container: "no"` oder `config` markiert). In eigenen Worten:

- **1.1.2** will `/tmp` auf einem eigenen Dateisystem mit `nodev`, `nosuid` und `noexec`, dieselben
  Optionen auf `/dev/shm` und `/var/tmp`, `nodev` auf `/home`, und eigene Dateisysteme für `/var`,
  `/var/tmp`, `/var/log`, `/var/log/audit` und `/home`. Es schützt davor, dass eine volle Platte das
  ganze System anhält (eine Log-Flut füllt `/var/log`, nicht `/`), und vor Programmen,
  Gerätedateien und Set-User-ID-Dateien an Orten, an denen jeder schreiben kann. In neueren
  Benchmarks sind die eigenen Partitionen unterhalb von `/var` und für `/home` oft Level 2, die
  Optionen Level 1 - sieh im PDF deiner Distribution nach; der Lab-Katalog führt 1.1.2 als Level 1.
- **1.3** will das MAC-System installiert, beim Start aktiviert (nicht auf der
  Kernel-Kommandozeile abgeschaltet), im Durchsetzungsmodus, und eine Prüfung auf eingeschränkte
  Prozesse. Es begrenzt, was ein kompromittierter Dienst tun kann, selbst mit root-Rechten.
- **1.4** will ein Bootloader-Passwort und die Bootloader-Konfiguration nur für root lesbar. Es
  schützt davor, dass jemand an der Konsole den Start verändert - was für eine VM, deren Konsole
  hinter der Zugriffskontrolle des Hypervisors liegt, weniger zählt; auch deshalb geht es bei dem
  Punkt um Defence in Depth.
- **2.3** will einen Zeitdienst, konfiguriert mit autorisierten Servern und, wo der Dienst es
  unterstützt, als unprivilegierter Benutzer laufend.

Mehrere dieser Punkte sind ganz oder teilweise *Manual*: Ein Werkzeug kann die Mount-Optionen lesen,
aber nur du weißt, ob ein eigenes `/var` geplant war; es kann den SELinux-Modus lesen, aber nicht,
ob die Policy zur Anwendung passt.

## Plattformunterschiede

| os_family | Hosts | MAC ab Werk | Bootloader | Zeitdienst |
|---|---|---|---|---|
| Debian | debian, ubuntu | AppArmor (Debian seit 10, Ubuntu) | GRUB 2: `/boot/grub/grub.cfg`, `update-grub`, `grub-mkpasswd-pbkdf2` | debian: systemd-timesyncd oder chrony; ubuntu: chrony mit NTS seit 25.10 |
| RedHat | rocky, alma, fedora | SELinux, `targeted`, Durchsetzung | GRUB 2: `/boot/grub2/`, `grub2-setpassword` schreibt `user.cfg` | chrony |
| Suse | opensuse | SELinux mit Durchsetzung seit Leap 16 (AppArmor bis 15.6, nach der Installation weiter wählbar) | GRUB 2: `/boot/grub2/`; GRUB2-BLS und systemd-boot als Alternativen | chrony |
| Alpine | alpine | keine eingerichtet | extlinux (BIOS) oder GRUB (UEFI), vom Installer gewählt | in `setup-ntp` gewählt: BusyBox-`ntpd` (die Standardantwort seit alpine-conf 3.20), chrony oder OpenNTPD |
| Archlinux | arch | keine eingerichtet; AppArmor braucht den Kernel-Parameter `lsm=` | deine Wahl (GRUB, systemd-boot, ...) | systemd-timesyncd, Teil von systemd, von Hand aktiviert |

Die Tabelle beschreibt Installationen, nicht die Lab-Images: Die Images installieren keine
MAC-Werkzeuge, Bootloader oder Zeitdienste. Unter Alpine 3.24 ist das Paket `chrony` ohne NTS
gebaut; das Paket `chrony-nts` hat es (beide chrony 4.8, gemessen auf dem alpine-Target des Labs).

### In den Lab-Containern

Keiner der vier Bereiche lässt sich üben, und jeder aus einem eigenen Grund (siehe
[Container-Grenzen](../CONTAINER_LIMITS.de.md)): Die Mounts setzt die Container-Runtime (Dockers
`/dev/shm`) oder systemd im Image (`tmp.mount`); Sicherheitsmodul, Boot-Optionen und Uhr gehören
dem Kernel des Hosts; und kein Target startet über einen Bootloader. Was die Beispiele dieser
Lektion über Kernel, Boot-Optionen und Synchronisation melden, hängt von deinem Host ab - oben sind
WSL2-Werte zitiert; auf einem Linux-Host oder dem GitHub-Runner siehst du die dieses Hosts.

Alle Beispiele lesen nur, außer `fstab.yml`, das die Wegwerfdatei `/tmp/lesson17.fstab` schreibt
und von seinem letzten Befehl aufgeräumt wird. Keins ändert einen Mount, ein Sicherheitsmodul, eine
Boot-Einstellung oder die Uhr.

## Stolperfallen

| Symptom | Ursache | Lösung |
|---|---|---|
| Ein Audit der Mount-Optionen findet kein `/tmp` oder `/dev/shm` auf einem Host, der sie hat | `ansible_facts.mounts` lässt jeden Mount weg, dessen Gerät nicht mit `/` beginnt (`tmpfs`, `overlay`) | `/proc/self/mounts` lesen |
| `apparmor: enabled`, aber nichts ist eingeschränkt | der Fact prüft nur, ob `/sys/kernel/security/apparmor` existiert | `aa-status` fragen, die Profile ansehen |
| `Missing selinux Python library` auf einem Host mit SELinux-Werkzeugen | der Fact braucht die Shared Library `libselinux.so.1` | die Bibliothek installieren (es ist die C-Bibliothek, kein Python-Paket) |
| `--check` eines Mount-Tasks meldet `changed` und legt eine leere fstab an | `ansible.posix.mount` legt die Datei an, bevor es vergleicht | Prüfungen gegen eine Wegwerf-`fstab` laufen lassen; seinen Check-Modus nicht als nur lesend nehmen |
| Paketinstallationen scheitern nach `noexec` auf `/tmp` oder `/var/tmp` | Skripte entpacken und starten von dort | mit einem Canary ausrollen, die Paket-Jobs testen |
| Die Konsole fragt bei jedem Start nach dem GRUB-Passwort | den Menüeinträgen fehlt `--unrestricted` | Passwort nur zum Ändern, Starten ohne Einschränkung |
| Die Uhr des Hosts springt nach einem Test | ein Zeitdienst lief in einem privilegierten Container | nur konfigurieren (`lab_in_container`) |
| OpenSCAP meldet in einem Container viele Regeln als `notapplicable` | ihre Plattformprüfung findet `/.dockerenv` oder kein Kernel-Paket | eine VM scannen; bei *jeder* Regel siehe L21 |

## Übungen

Diese Lektion hat keine eigene Übung: Keiner ihrer vier Bereiche lässt sich in den Containern üben.
Drei Übungen nutzen dasselbe Muster bei Controls, die sich wenigstens konfigurieren lassen - die
Konfiguration schreiben, den Schritt schützen, der auf den Host wirken würde:
[2.03](../../exercises/stage2-building-blocks/2.03-disable-kernel-modules/README.de.md)
(Kernel-Module),
[2.04](../../exercises/stage2-building-blocks/2.04-sysctl-network/README.de.md) (sysctl) und
[3.04](../../exercises/stage3-intermediate/3.04-auditd-rules/README.de.md) (auditd).
[5.01](../../exercises/stage5-capstone/5.01-capstone-cis-role/README.de.md) meldet ein Control mit
Grund als `not-applicable`, und
[6.01](../../exercises/stage6-beyond-the-benchmark/6.01-testing-the-role/README.de.md) baut das
Molecule-Szenario, das die geschützten Tasks auf einer VM laufen lassen könnte.
[6.04](../../exercises/stage6-beyond-the-benchmark/6.04-openscap-scan/README.de.md) scannt vier
Targets mit OpenSCAP und zeigt die Plattformprüfungen dieser Lektion bei der Arbeit.

Starte eine Übung mit `lab start <id>`; `lab show <id>` gibt ihre README aus.

## Selbstkontrolle

1. Jedes Target meldet denselben Kernel und dieselben Boot-Optionen. Was sagt dir das über ein
   Audit von 1.3 und 1.4 in einem Target?

   <details><summary>Antwort</summary>

   Dass Kernel, Kommandozeile und Sicherheitsmodule die des Hosts sind. Ein Audit des
   SELinux-Modus oder der Boot-Optionen in einem Target liest den Zustand des Hosts, und eine
   Änderung - ein Kernel-Parameter, ein LSM - ginge nur auf dem Host. Einen eigenen Bootloader
   haben die Targets auch nicht. Beide Controls lassen sich nur auf einer Maschine prüfen und
   durchsetzen, die ihren eigenen Kernel startet.

   </details>

2. Eine Rolle prüft die Optionen von `/dev/shm` mit `ansible_facts.mounts` und meldet auf jedem
   Host "nicht eingehängt", VMs eingeschlossen. Warum, und was liest du stattdessen?

   <details><summary>Antwort</summary>

   Die Facts listen nur Mounts, deren Gerät mit `/` beginnt (oder die `:/` enthalten). `/dev/shm`
   ist ein `tmpfs` mit dem Gerät `tmpfs` oder `shm`, steht also nie in der Liste - auf einer VM
   genauso wie in einem Container. Die Mount-Tabelle des Kernels, `/proc/self/mounts`, hat jeden
   Mount mit den wirksamen Optionen; nimm die letzte Zeile eines Mountpunkts, weil ein späterer
   Mount einen früheren verdeckt.

   </details>

3. Du willst `noexec` auf `/var/tmp` jetzt, ohne Neustart, und auch nach dem nächsten Neustart.
   Welchen `state` von `ansible.posix.mount` nimmst du, und was prüfst du vor dem Ausrollen?

   <details><summary>Antwort</summary>

   `mounted`: Es schreibt die fstab-Zeile und hängt das Dateisystem mit den neuen Optionen ein
   oder neu ein. `remounted` allein überlebte keinen Neustart, `present` allein änderte bis zum
   Neustart nichts. Vor dem Ausrollen: ob `/var/tmp` überhaupt ein eigenes Dateisystem ist (sonst
   gibt es nichts, das sich mit anderen Optionen neu einhängen ließe), und ob Installer oder Jobs
   Programme von dort starten - zuerst auf einem Canary.

   </details>

4. Warum kommt ein GRUB-Passwort meist mit `--unrestricted`, und wohin gehört sein Hash?

   <details><summary>Antwort</summary>

   Ohne `--unrestricted` fragt jeder Start eines Menüeintrags nach dem Passwort, ein unbeaufsichtigter
   Neustart hängt also an der Konsole. Ziel des Controls ist, Änderungen am Start zu verhindern,
   nicht den Start selbst. Der Hash ist ein Geheimnis - mit ihm kann ein Angreifer Passwörter
   offline durchprobieren -, gehört also in einen Vault (L12) und darf nicht im Log erscheinen.

   </details>

5. Deine Rolle installiert chrony und soll es auf VMs starten, im Lab aber nicht. Auf welche zwei
   Arten kann sie entscheiden, und warum soll der Bericht 2.3 trotzdem aufführen?

   <details><summary>Antwort</summary>

   Mit einer expliziten Inventarvariable wie `lab_in_container` oder mit einer Prüfung der Facts
   wie `ansible_facts.virtualization_type`. Die Variable ist eine geprüfte Entscheidung, die
   Prüfung braucht keine Änderung am Inventar, hängt aber an einer Heuristik. In beiden Fällen wird
   die Konfiguration trotzdem geschrieben, und der Bericht zeigt den Start mit Grund als nicht
   anwendbar; das Control wegzulassen ließe das Ergebnis besser aussehen, als der Host ist.

   </details>

## Weiterführendes

- [Container-Grenzen](../CONTAINER_LIMITS.de.md) - die Regeln, denen das Lab folgt, und die Bereiche, die es nicht zeigen kann
- [L14 - Produktiver Rollout](L14-production-rollout.de.md#vorabprüfung-und-gate-prüfen-bevor-du-änderst) - die Mount-Facts und die Container-Wurzel
- [`ansible.posix.mount`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/posix/mount_module.html) - States, `fstab`, `opts`
- [`ansible.posix.selinux`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/posix/selinux_module.html) - Policy, Modus, `reboot_required`
- [`community.general.sefcontext`](https://docs.ansible.com/projects/ansible/latest/collections/community/general/sefcontext_module.html) - Regeln für Dateikontexte
- [Linux Security Modules](https://docs.kernel.org/admin-guide/LSM/index.html) - wie der Kernel seine Sicherheitsmodule stapelt
- [Debian 13 Release Notes: `/tmp` in einem tmpfs](https://www.debian.org/releases/trixie/release-notes/issues.en.html#the-temporary-files-directory-tmp-is-now-stored-in-a-tmpfs) - der neue Standard und seine Folgen
- [openSUSE Leap 16.0 Release Notes](https://doc.opensuse.org/release-notes/x86_64/openSUSE/Leap/16.0/html/release-notes-leap-160/) - SELinux als Standard-LSM
- [GRUB-Handbuch: Authentifizierung und Autorisierung](https://www.gnu.org/software/grub/manual/grub/html_node/Authentication-and-authorization.html) - Superuser, `password_pbkdf2`, `--unrestricted`
- [RHEL: GRUB mit einem Passwort schützen](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/8/html/managing_monitoring_and_updating_the_kernel/assembly_protecting-grub-with-a-password_managing-monitoring-and-updating-the-kernel) - `grub2-setpassword` und `user.cfg`
- [Ubuntu: über Zeitsynchronisation](https://ubuntu.com/server/docs/explanation/networking/about-time-synchronisation/) - chrony und NTS seit 25.10
- [chrony-Dokumentation](https://chrony-project.org/documentation.html) - `chrony.conf`, `pool`, `server`, NTS
- [ComplianceAsCode: die Plattform `machine`](https://github.com/ComplianceAsCode/content/blob/master/shared/applicability/machine.yml) - die Container-Prüfung des SCAP Security Guide
- [Glossar](../GLOSSARY.de.md) - Begriffe dieser Lektion: GRUB password, LSM, MAC, mount options, NTS
