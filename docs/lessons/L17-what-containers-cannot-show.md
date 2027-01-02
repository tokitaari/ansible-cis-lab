# L17 - What the containers cannot show: partitions, MAC, bootloader and time

*[Deutsch](L17-what-containers-cannot-show.de.md)*

| Exercises | CIS sections | Reading time | Builds on |
|---|---|---|---|
| - | 1.1.2, 1.3, 1.4, 2.3 | ~30 min | L01, L04, L05, L10, L14 |

Four areas of every Linux benchmark have no exercise in this lab: separate partitions and mount
options, mandatory access control, the bootloader, and time synchronisation. Each of them belongs
to something a container does not own - the disks, the kernel, the boot process or the clock.
This lesson shows what the targets report about these areas, why the answers come from your host
and not from the target, what the controls ask for on a real machine and how a role handles a
control that cannot run where it is tested.

## Learning goals

After this lesson you can ...

- [ ] explain why a container reports the host's kernel, boot options, security modules and clock
- [ ] read mount options from the kernel's mount table instead of `ansible_facts.mounts`, and say which mounts the facts leave out
- [ ] describe what `ansible.posix.mount` does in its `present`, `mounted`, `remounted` and `ephemeral` states, and why a partition is decided at installation
- [ ] tell from the facts and from `/sys/kernel/security/lsm` which security module is active, and know what the two facts actually test
- [ ] name the parts of a bootloader password: the PBKDF2 hash, the superuser, `--unrestricted` and the file permissions
- [ ] explain why a time daemon must not run in a privileged container, and how a role marks a control as not applicable with a reason

## Theory

### One kernel, many userlands

A container is a group of processes with its own view of the file system, the network and the
process list - but the kernel underneath is the host's. Everything the kernel owns is shared: the
loaded modules (L05), the security module, the command line the kernel was booted with, and the
clock. The facts say so plainly:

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

All eight targets report `docker / guest`, and all eight report the same kernel and the same boot
options - on WSL2 the kernel `6.6.87.2-microsoft-standard-WSL2` with options such as `initrd`,
`WSL_ROOT_INIT` and `hv_utils.timesync_implicit` (measured with ansible-core 2.22.1). A debian
userland on a Microsoft kernel: that is the host speaking. On a real server the same play prints
the server's own kernel and options such as `BOOT_IMAGE`, `root` and `ro`, which come from its
bootloader.

`systemd-detect-virt` may name it differently: on WSL2 it printed `wsl` inside the seven systemd
targets, not `docker`. Both agree on what matters here - the targets have no kernel of their own.

### Partitions and mount options

A partition is a block device with its own file system; a mount option is a flag the kernel
applies to every file on that mount. The benchmarks ask for both: separate file systems for
`/tmp`, `/var` and the directories below it, and `/home`, so that one of them filling up does not
stop the others; and the options `nodev` (device files are ignored), `nosuid` (set-user-ID bits
are ignored) and `noexec` (programs cannot be started from it) where users can write - `/tmp`,
`/var/tmp`, `/dev/shm` and, with `nodev`, `/home`.

An audit of the options needs the options *in effect*, and they are in the kernel's mount table.
The facts look like the obvious source, but `ansible_facts.mounts` lists only mounts whose device
starts with `/` (or `\`, or holds `:/` like an NFS export). A `tmpfs` has the device `tmpfs`, the
container root has `overlay` (L14), so neither is listed - on a real host too: on a test VM the
facts listed `/` on `/dev/vda` and left out `/dev/shm`. Read the table itself:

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

Each line of `/proc/self/mounts` is device, mount point, type, options and two numbers; `split`
makes a list of it, `selectattr(1, ...)` picks by mount point and `map(attribute=3)` takes the
options. `last` matters: a later mount on the same point hides the earlier one. (`findmnt` is
missing on alpine and opensuse.)

What the targets show (measured): the facts column is `-` for every path. In the kernel column,
`/dev/shm` is Docker's own `tmpfs` with `nosuid,nodev,noexec` on all eight - set by the container
runtime, not by the distribution. `/tmp` is a `tmpfs` with `nosuid,nodev` (no `noexec`) on debian,
ubuntu, fedora, opensuse and arch, mounted by systemd's `tmp.mount`; on rocky and alma the unit is
disabled and on alpine there is no systemd, so `/tmp` is a directory on the root. `/var/tmp` and
`/home` are never separate. Debian 13 made a `tmpfs` `/tmp` the default for new systems, so this
part of the picture is also what a real debian host shows.

### Changing mount options with Ansible

`ansible.posix.mount` manages both halves of a mount - the line in `/etc/fstab` and the mounted
file system - and its `state` says which:

| `state` | fstab | mounted file system |
|---|---|---|
| `present` | writes the line | untouched |
| `mounted` | writes the line | mounts it, or remounts it when the line changed |
| `remounted` | untouched (the line must exist) | remounts, with `opts` if given |
| `ephemeral` | ignored | mounts it, or remounts it, without an fstab line |
| `unmounted` | untouched | unmounts it |
| `absent` | removes the line | unmounts it and removes the mount point |
| `absent_from_fstab` | removes the line | untouched |

The module has a parameter `fstab`, which points it at another file. That is the safe way to see
it work in the lab - nothing is mounted, and nothing reads the file. Save the play as `fstab.yml`:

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

Two surprises in the first two lines (measured with ansible.posix 2.2.2 on all eight targets):
`--check` reports `changed` and *creates* the file, empty, and `--diff` prints nothing - the module
has no diff support. The real run writes `tmpfs /var/tmp tmpfs nodev,nosuid,noexec 0 0`, the
second run reports `ok`, and the last line removes the scratch file.

On a real host, options are only half of the control: a separate partition is decided at
installation (kickstart, preseed, AutoYaST or the layout of a cloud image), and moving `/var`
later means copying data in a maintenance window. And `noexec` breaks installers and package
scripts that run from `/tmp` or `/var/tmp` - roll it out with a canary first (L14).

### Mandatory access control: SELinux and AppArmor

File permissions let the owner of a file decide who may use it (discretionary access control). A
**mandatory access control** (MAC) system adds rules that no owner can change, not even root: a
web server may read its content and nothing else, whatever the file modes say. On Linux it is a
**Linux Security Module** (LSM) in the kernel - SELinux labels every file and process and writes
rules between labels; AppArmor confines programs by path in profiles. The kernel lists the active
modules in `/sys/kernel/security/lsm`, and the facts have one entry for each of the two systems:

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

In the lab the list is `not readable`: the security file system is not mounted inside the
containers. The facts are worth reading closely, because their names promise more than they test:

- `apparmor.status` is `enabled` when the directory `/sys/kernel/security/apparmor` exists - and
  nothing else. It does not say whether a single profile is loaded or enforcing.
- `selinux.status` comes from the C library `libselinux`, which Ansible loads directly. Where the
  library is installed the targets answer `disabled` (debian, ubuntu, rocky, alma, fedora,
  opensuse); where it is missing they answer `Missing selinux Python library` (arch, alpine) - the
  message names a Python library, but it is the shared library that is missing. On an SELinux
  host the entry also holds `mode`, `config_mode` and `policyvers`.

For the configuration, `ansible.posix.selinux` sets the policy and the mode in
`/etc/selinux/config` and reports `reboot_required` when the change needs a reboot - always the
case between `disabled` and the other two modes: the kernel decides at boot whether SELinux runs
at all, and coming back from `disabled` means relabelling the file system.
`ansible.posix.seboolean` switches policy booleans, and `community.general.sefcontext` adds file
context rules. AppArmor has no module in `ansible.posix` or `community.general`: its profiles are
files in `/etc/apparmor.d/`, loaded with `apparmor_parser`. The usual path for both is the same:
permissive (SELinux) or complain mode (AppArmor) first, read the denials in the audit log, fix the
policy, then enforce.

### The bootloader

Whoever sits at the console - or at a virtual console - can edit the kernel command line before
the system starts: `init=/bin/sh` gives a root shell without a password, `selinux=0` or
`apparmor=0` starts the system without its MAC. A bootloader password stops the editing. For GRUB
it has four parts:

- a **superuser** (`set superusers=...`) and a password line `password_pbkdf2 <user> <hash>`; the
  hash comes from `grub-mkpasswd-pbkdf2` (`grub2-mkpasswd-pbkdf2` on the Red Hat family) and
  starts with `grub.pbkdf2.sha512.`. It is a secret like a password hash: keep it in a vault (L12)
  and never log it.
- **`--unrestricted`** on the menu entries, or every normal boot waits for the password. The
  usual goal is "editing needs the password, booting does not".
- the **files**: the hand-edited parts (`/etc/default/grub`, `/etc/grub.d/`, on the Red Hat family
  `user.cfg`) and the generated `grub.cfg`, readable for root only. `grub.cfg` is regenerated
  with the family's tool (`update-grub`, `grub2-mkconfig`), so a task changes the sources and a
  handler regenerates.
- a **test** on a console: a broken password line locks you out of the menu, the one place you
  need in an emergency.

The Red Hat family packs the first part into a command: `grub2-setpassword` writes the hash to
`/boot/grub2/user.cfg`, which `grub.cfg` reads. A role can write that file itself from a vaulted
variable. The lab has nothing to protect:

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

The list is empty on all eight targets: `/boot` is an empty directory on six of them and missing
on alma and alpine, and no GRUB tool is installed. A container is started by the runtime, not by
a bootloader.

### Time synchronisation

Logs from several hosts can only be put in order when the clocks agree; Kerberos, TLS
certificates and one-time passwords fail when they do not. The benchmarks want exactly one time
daemon, configured with the organisation's servers - chrony, systemd-timesyncd or another, but
not two that fight over the clock. chrony can also authenticate its servers with **NTS** (Network
Time Security), so that a forged server cannot move the clock; Ubuntu turns it on by default since
25.10.

Setting the clock needs the capability `CAP_SYS_TIME`, and the clock is the kernel's - one for the
host and all its containers. A privileged container has every capability (the targets'
`CapEff` is `000001ffffffffff`), so a time daemon in a target would set your host's clock. The
units know this: `systemd-timesyncd.service` carries `ConditionVirtualization=!container` and
skips itself in a container. See what the targets have:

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

Measured: no target has chrony. fedora and arch have the systemd-timesyncd unit (disabled on
fedora, enabled on arch), and on both it is inactive because its condition failed. alpine lists
BusyBox's `ntpd`, stopped - OpenRC services have no `status` key, hence the `default`. The other
hosts show nothing and the task skips them. Still, `timedatectl` says `NTPSynchronized=yes` on
every systemd target: the flag is the kernel's, so it reports the host's synchronisation (on WSL2
the Hyper-V time service).

A role for 2.3 can do its real work in the lab anyway: install the package, write the
configuration (`pool` or `server` lines, for chrony the user it drops to) and leave the service
alone when `lab_in_container` is true - the same split as 2.04 and 3.04.

### A role that knows its limits

The examples above show two ways for a role to find out where it runs:

- an **explicit switch** such as `lab_in_container`, set in the inventory (L05). It is a decision
  that someone made and can review, and it is the same on every host of the group.
- a **detection** from the facts, `ansible_facts.virtualization_type in ['docker', 'podman',
  'container', 'lxc']`. It needs no inventory change but trusts a heuristic, and the values
  differ between runtimes.

ComplianceAsCode, the project behind the SCAP Security Guide, uses the second way: rules that only
make sense on a real machine carry a platform check. `machine` tests for `/.dockerenv` and
`/run/.containerenv`; the far more frequent `system_with_kernel` tests for an installed kernel
package. In the CIS Level 1 server profile for Debian 13, 7 of 427 rules depend on the first and 228
on the second (measured at the commit in the control node). The others are evaluated in a container
as well. A scan in which *no* rule is evaluated has another cause: the content is made for another
operating system. L21 explains both, and exercise 6.04 shows them.

Either way the control does not vanish: it is reported as not applicable *with the reason* (L10),
the guarded tasks stay in the role and get tested where they can run - a VM per family, driven by
a Molecule scenario (L18). A report that silently leaves out 1.1.2, 1.3, 1.4 and 2.3 looks better
than the host is.

## CIS background

The four areas sit in sections 1 and 2 of the benchmarks
([the control catalogue](../../cis-catalogue/controls.yml): 1.1.2, 1.3, 1.4, 2.3, all marked
`container: "no"` or `config`). In our own words:

- **1.1.2** wants `/tmp` on its own file system with `nodev`, `nosuid` and `noexec`, the same
  options on `/dev/shm` and `/var/tmp`, `nodev` on `/home`, and separate file systems for `/var`,
  `/var/tmp`, `/var/log`, `/var/log/audit` and `/home`. It protects against a full disk taking the
  whole system down (a log flood fills `/var/log`, not `/`) and against programs, device files
  and set-user-ID files placed where every user can write. In recent benchmarks the separate
  partitions below `/var` and for `/home` are often Level 2, the options Level 1 - check the PDF
  of your distribution; the lab catalogue keeps 1.1.2 at Level 1.
- **1.3** wants the MAC system installed, enabled at boot (not switched off on the kernel command
  line), in enforcing mode, and a check for confined processes. It limits what a compromised
  service can do even with root rights.
- **1.4** wants a bootloader password and the bootloader configuration readable by root only. It
  protects against someone at the console changing the boot - which matters less for a VM whose
  console is behind the hypervisor's access control, and is one reason the item is about
  defence in depth.
- **2.3** wants one time daemon, configured with authorised servers and running as an
  unprivileged user where the daemon supports it.

Several of these items are *Manual* or partly so: a tool can read the mount options, but only you
know whether a separate `/var` was planned; it can read the SELinux mode, but not whether the
policy fits the application.

## Platform differences

| os_family | Hosts | MAC by default | Bootloader | Time daemon |
|---|---|---|---|---|
| Debian | debian, ubuntu | AppArmor (Debian since 10, Ubuntu) | GRUB 2: `/boot/grub/grub.cfg`, `update-grub`, `grub-mkpasswd-pbkdf2` | debian: systemd-timesyncd or chrony; ubuntu: chrony with NTS since 25.10 |
| RedHat | rocky, alma, fedora | SELinux, `targeted`, enforcing | GRUB 2: `/boot/grub2/`, `grub2-setpassword` writes `user.cfg` | chrony |
| Suse | opensuse | SELinux enforcing since Leap 16 (AppArmor up to 15.6, still selectable after installation) | GRUB 2: `/boot/grub2/`; GRUB2-BLS and systemd-boot as alternatives | chrony |
| Alpine | alpine | none set up | extlinux (BIOS) or GRUB (UEFI), chosen by the installer | chosen in `setup-ntp`: BusyBox `ntpd` (the default answer since alpine-conf 3.20), chrony or OpenNTPD |
| Archlinux | arch | none set up; AppArmor needs the `lsm=` kernel parameter | your choice (GRUB, systemd-boot, ...) | systemd-timesyncd, part of systemd, enabled by hand |

The table describes installations, not the lab images: the images install none of the MAC tools,
bootloaders or time daemons. On Alpine 3.24 the package `chrony` is built without NTS; the package
`chrony-nts` has it (both chrony 4.8, measured on the lab's alpine target).

### In the lab containers

None of the four areas can be practised, and each for its own reason (see
[container limits](../CONTAINER_LIMITS.md)): the mounts are set by the container runtime (Docker's
`/dev/shm`) or by systemd inside the image (`tmp.mount`); the security module, the boot options
and the clock belong to the host's kernel; and no target boots through a bootloader. What the
examples of this lesson report about kernel, boot options and synchronisation depends on your
host - WSL2 values are quoted above; on a Linux host or the GitHub runner you see that host's.

All examples only read, except `fstab.yml`, which writes the scratch file `/tmp/lesson17.fstab`
and is cleaned up by its last command. None of them changes a mount, a security module, a boot
setting or the clock.

## Pitfalls

| Symptom | Cause | Fix |
|---|---|---|
| A mount-option audit finds no `/tmp` or `/dev/shm` on a host that has them | `ansible_facts.mounts` leaves out every mount whose device does not start with `/` (`tmpfs`, `overlay`) | read `/proc/self/mounts` |
| `apparmor: enabled`, but nothing is confined | the fact only tests whether `/sys/kernel/security/apparmor` exists | ask `aa-status`, look at the profiles |
| `Missing selinux Python library` on a host with SELinux tools | the fact needs the shared library `libselinux.so.1` | install the library (it is the C library, not a Python package) |
| `--check` of a mount task reports `changed` and creates an empty fstab | `ansible.posix.mount` creates the file before it compares | run checks against a scratch `fstab`; do not take its check mode as read-only |
| Package installs fail after `noexec` on `/tmp` or `/var/tmp` | scripts unpack and run from there | roll out with a canary, test the package jobs |
| The console asks for the GRUB password at every boot | the menu entries lack `--unrestricted` | password for editing only, booting unrestricted |
| The host's clock jumps after a test | a time daemon ran in a privileged container | configure only (`lab_in_container`) |
| OpenSCAP reports many rules `notapplicable` in a container | their platform check finds `/.dockerenv` or no kernel package | scan a VM; for *every* rule see L21 |

## Exercises

This lesson has no exercise of its own: none of its four areas can be practised in the containers.
Three exercises use the same pattern on controls that can at least be configured - write the
configuration, guard the step that would act on the host:
[2.03](../../exercises/stage2-building-blocks/2.03-disable-kernel-modules/README.md) (kernel
modules),
[2.04](../../exercises/stage2-building-blocks/2.04-sysctl-network/README.md) (sysctl) and
[3.04](../../exercises/stage3-intermediate/3.04-auditd-rules/README.md) (auditd).
[5.01](../../exercises/stage5-capstone/5.01-capstone-cis-role/README.md) reports a control as
`not-applicable` with a reason, and
[6.01](../../exercises/stage6-beyond-the-benchmark/6.01-testing-the-role/README.md) builds the
Molecule scenario that could run the guarded tasks on a VM.
[6.04](../../exercises/stage6-beyond-the-benchmark/6.04-openscap-scan/README.md) scans four targets
with OpenSCAP and shows the platform checks of this lesson at work.

Start an exercise with `lab start <id>`; `lab show <id>` prints its README.

## Self-check

1. Every target reports the same kernel and the same boot options. What does that tell you about
   an audit of 1.3 and 1.4 inside a target?

   <details><summary>Answer</summary>

   That the kernel, its command line and its security modules are the host's. An audit of the
   SELinux mode or of the boot options in a target reads the host's state, and a change - a
   kernel parameter, an LSM - could only be made on the host. The targets have no bootloader of
   their own either. Both controls can only be audited and enforced on a machine that boots its
   own kernel.

   </details>

2. A role checks the options of `/dev/shm` with `ansible_facts.mounts` and reports "not mounted"
   on every host, VMs included. Why, and what do you read instead?

   <details><summary>Answer</summary>

   The facts list only mounts whose device starts with `/` (or holds `:/`). `/dev/shm` is a
   `tmpfs` with the device `tmpfs` or `shm`, so it is never in the list - on a VM as well as in a
   container. The kernel's mount table `/proc/self/mounts` has every mount with the options in
   effect; take the last line for a mount point, because a later mount hides an earlier one.

   </details>

3. You want `noexec` on `/var/tmp` now, without a reboot, and after the next reboot too. Which
   `state` of `ansible.posix.mount` do you use, and what do you check before the rollout?

   <details><summary>Answer</summary>

   `mounted`: it writes the fstab line and mounts or remounts the file system with the new
   options. `remounted` alone would not survive a reboot, `present` alone would change nothing
   until the reboot. Before the rollout: whether `/var/tmp` is a file system of its own at all
   (else there is nothing to remount with other options), and whether installers or jobs run
   programs from it - on a canary first.

   </details>

4. Why does a GRUB password usually come with `--unrestricted`, and where does its hash belong?

   <details><summary>Answer</summary>

   Without `--unrestricted` every boot of a menu entry asks for the password, so an unattended
   reboot hangs at the console. The goal of the control is to stop changes to the boot, not the
   boot itself. The hash is a secret - with it an attacker can try passwords offline - so it
   belongs in a vault (L12) and must not appear in the log.

   </details>

5. Your role installs chrony and should start it on VMs but not in the lab. Which two ways can it
   decide, and why should the report still list 2.3?

   <details><summary>Answer</summary>

   An explicit inventory variable such as `lab_in_container`, or a test of the facts such as
   `ansible_facts.virtualization_type`. The variable is a reviewed decision, the test needs no
   inventory change but depends on a heuristic. In both cases the configuration is still written
   and the report shows the start as not applicable with the reason; leaving the control out would
   make the result look better than the host is.

   </details>

## Further reading

- [Container limits](../CONTAINER_LIMITS.md) - the rules the lab follows and the areas it cannot show
- [L14 - Production rollout](L14-production-rollout.md#preflight-and-gate-check-before-you-change) - the mount facts and the container root
- [`ansible.posix.mount`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/posix/mount_module.html) - states, `fstab`, `opts`
- [`ansible.posix.selinux`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/posix/selinux_module.html) - policy, mode, `reboot_required`
- [`community.general.sefcontext`](https://docs.ansible.com/projects/ansible/latest/collections/community/general/sefcontext_module.html) - file context rules
- [Linux Security Modules](https://docs.kernel.org/admin-guide/LSM/index.html) - how the kernel stacks its security modules
- [Debian 13 release notes: `/tmp` in a tmpfs](https://www.debian.org/releases/trixie/release-notes/issues.en.html#the-temporary-files-directory-tmp-is-now-stored-in-a-tmpfs) - the new default and its consequences
- [openSUSE Leap 16.0 release notes](https://doc.opensuse.org/release-notes/x86_64/openSUSE/Leap/16.0/html/release-notes-leap-160/) - SELinux as the default LSM
- [GRUB manual: authentication and authorisation](https://www.gnu.org/software/grub/manual/grub/html_node/Authentication-and-authorization.html) - superusers, `password_pbkdf2`, `--unrestricted`
- [RHEL: protecting GRUB with a password](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/8/html/managing_monitoring_and_updating_the_kernel/assembly_protecting-grub-with-a-password_managing-monitoring-and-updating-the-kernel) - `grub2-setpassword` and `user.cfg`
- [Ubuntu: about time synchronisation](https://ubuntu.com/server/docs/explanation/networking/about-time-synchronisation/) - chrony and NTS since 25.10
- [chrony documentation](https://chrony-project.org/documentation.html) - `chrony.conf`, `pool`, `server`, NTS
- [ComplianceAsCode: the `machine` platform](https://github.com/ComplianceAsCode/content/blob/master/shared/applicability/machine.yml) - the container check of the SCAP Security Guide
- [Glossary](../GLOSSARY.md) - terms of this lesson: GRUB password, LSM, MAC, mount options, NTS
