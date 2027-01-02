# Container limits - what the lab can and cannot show

*[Deutsch](CONTAINER_LIMITS.de.md)*

All targets share **one kernel - your host's**. Containers isolate *namespaces*, not the
kernel. To make most CIS controls realistic the targets run `privileged` with a real init
system. That brings a responsibility: some actions inside a target change your host.

## Rules used throughout the lab

| Never do this inside a target | Why | What the exercises do instead |
|---|---|---|
| `modprobe -r`, `rmmod`, loading modules | modules belong to the host kernel | write `/etc/modprobe.d` only (2.03) |
| `sysctl -w kernel.*` / `fs.*`, `sysctl -p` on such files | not namespaced → changes the host | persist only; `reload: false` (2.04) |
| start `auditd`, `auditctl`, `augenrules --load` | the audit subsystem is global | configure rules only (3.04) |
| set the clock (chrony/ntpd with CAP_SYS_TIME) | changes the host clock | not part of the exercises |
| `nft flush ruleset` | deletes Docker's DNS rules in the container namespace | own table `inet cis_filter` (4.07) |

The inventory variable `lab_in_container: true` (in `ansible/inventory/group_vars/all.yml`)
is the switch the reference solutions use. The same code does the full job on real VMs.

## Which CIS areas are realistic here

| Area | In the lab | Note |
|---|---|---|
| Packages, services, cron, banners | full | |
| SSH, sudo, PAM, password policy, accounts | full | real PAM stacks, real sshd |
| Network sysctls (`net.*`) | full | per network namespace |
| Host firewall (nftables) | full | in the container's network namespace |
| File permissions, AIDE | full | AIDE scans the container filesystem |
| Kernel modules, process hardening sysctls | config only | effect is host-wide |
| auditd | config only | effect is host-wide |
| Separate partitions, mount options | not possible | needs block devices / a VM |
| Bootloader (GRUB password, permissions) | not possible | containers do not boot via GRUB |
| SELinux / AppArmor enforcement | not possible | the LSM belongs to the host kernel |
| Time synchronisation | not possible | would change the host clock |

## Side effects you might notice

- `systemd-sysctl.service` in the targets applies `/etc/sysctl.d` at container start. After
  exercise 2.04 that includes the `kernel.*` values from `60-cis-kernel.conf` (ASLR=2,
  suid_dumpable=0, ptrace_scope=1). These are hardening values and usually already the
  default on modern hosts; if you prefer to avoid it, mask the unit in the target images
  (`systemctl mask systemd-sysctl.service` in `targets/common/bootstrap.sh`).
- Privileged containers can see host devices. Nothing in the exercises touches them.
- Free space: `df /` in a target shows the overlay of the Docker host, i.e. on WSL2/Docker
  Desktop the virtual disk (VHDX, up to 1 TB), not the Windows drive behind it - when that
  drive is full, writes fail although `df` still reports plenty (thin provisioning, see 5.02).
  `ansible_facts.mounts` has no entry for `/` at all (the device `overlay` does not start
  with `/`); use `df -Pk /`. Check the real space on the host (`docker system df`, free space
  of the drive holding the VHDX).
- rsyslog on rocky and alma (exercise 4.09) gives up its capabilities with libcap-ng at start,
  also for `rsyslogd -N1`, and aborts when the kernel refuses. On the GitHub runner (kernel
  7.0) it did: `capng_apply=-4` (no `CAP_SETPCAP` for the bounding set), error -2455; on
  WSL2 (kernel 6.6) and on fedora it did not. `global(libcapng.default="off")` only stopped
  the abort: the error was still logged and `rsyslogd -N1` still exited 1 (measured on the
  runner). The rocky and alma images therefore ship `/etc/rsyslog.d/00-lab-container.conf`
  with `global(libcapng.enable="off")`: rsyslog keeps the capabilities of its unit and does not
  try to drop any. Do not copy the file to other families - an rsyslog built without libcap-ng
  rejects the option.
- OpenSCAP (6.04, 6.05) evaluates only part of a CIS profile here: rules that need a kernel package or
  a real machine are `notapplicable`, e.g. every SSH rule (debian: 160 of 427 rules evaluated). The
  packaged content evaluates no rule on rocky at all. Lesson
  [L21](lessons/L21-scanning-with-openscap.md) explains both.

## Want the full picture?

The roles are written to run on VMs unchanged: set `lab_in_container: false` in your own
inventory and the guarded tasks (module unloading, global sysctls, auditd service) become
active. A Vagrant/libvirt or cloud VM per distribution is the natural next step after the lab.
Lesson [L17](lessons/L17-what-containers-cannot-show.md) explains what the four areas marked
*not possible* above report in the targets and what they need on a VM.
