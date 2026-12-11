# Troubleshooting

*[Deutsch](TROUBLESHOOTING.de.md)*

| Symptom | Cause | Fix |
|---|---|---|
| A systemd target exits immediately / `Failed to mount cgroup` | cgroup setup of your Docker host | use cgroup v2 (default in current Docker Desktop/WSL2). Fallback per target in `compose.yaml`: `cgroup: host` and volume `/sys/fs/cgroup:/sys/fs/cgroup:rw` |
| `rocky`/`alma` fail with `Fatal glibc error: CPU does not support x86-64-v2/v3` | Enterprise Linux 10 requires an x86-64-v3 CPU | newer CPU, or switch the base image: `BASE_IMAGE=rockylinux/rockylinux:9` / `almalinux:9` (build arg in the Dockerfile) |
| `UNREACHABLE` right after `./lab.sh up` | targets still booting / key not installed yet | wait 30 s; `./lab.sh logs debian`; inside the target `systemctl status lab-keysync` |
| Every host `UNREACHABLE` after an exercise | sshd or firewall change locked you out | `./lab.sh reset all` (or the single host), fix the playbook, use `validate` and the dead-man switch |
| `sshd -t` fails with `Bad SSH2 KexAlgorithms` | an older OpenSSH does not know `mlkem768x25519-sha256` | remove it from the list (2.02 / role defaults) - all current lab images support it |
| Many checks fail only on `alpine` | Python missing | run exercise 0.02 or `lab solve 0.02` once after each `reset alpine` and after each `./lab.sh down` + `up` |
| Solved exercises undone, Python on `alpine` gone after `./lab.sh down` + `./lab.sh up` | `down` removes the containers; `up` creates fresh, non-compliant targets from the images - your progress in `./.lab` stays and still says *passed* | expected; to stop the lab without losing state use `./lab.sh pause` / `./lab.sh resume`. To catch up: `lab solve 0.02 -y`, then `lab solve <id> -y` for the exercises you need |
| `ansible.cfg` ignored, wrong inventory | lab on a world-writable mount (e.g. `/mnt/c` in WSL) | clone inside the Linux file system; `ANSIBLE_CONFIG` is set in the control node anyway |
| Files in `./work` owned by root on the host | started without `lab.sh` | start with `./lab.sh up` (sets `LAB_UID`/`LAB_GID`) or `LAB_UID=$(id -u) LAB_GID=$(id -g) docker compose up -d` |
| `lab check` prints `/lab/.lab/progress: Permission denied`, or files in `./work` belong to a large UID such as `100999` on the host | rootless Podman or rootless Docker: the container's UIDs are mapped into your subordinate range (`/etc/subuid`) | rootless Podman: start with `./lab.sh` / `.\lab.ps1` (they add `compose.podman.yaml`) and repair the owners once, see [INSTALL.md, Podman](../INSTALL.md#podman). Rootless Docker (untested): `LAB_UID=0 LAB_GID=0 ./lab.sh up` - `learner` is then root of the user namespace, which is you on the host |
| `package_facts` fails on Fedora/openSUSE | `python3-rpm` missing | rebuild the image (`./lab.sh destroy && ./lab.sh up`); on openSUSE the package name may differ (`python313-rpm`) |
| `Fedora 45` wanted | the image tag is `fedora:44` while 45 is not released | change `BASE_IMAGE` in `targets/fedora/Dockerfile` |
| Image pull fails on `archlinux:latest` for arm64 | no official arm64 Arch image | remove the `arch` service on Apple Silicon or use an arm64 community image |
| `lab check` passes state checks but reports *not idempotent* | your playbook reports `changed` in `--check` | look at the tasks listed as `changed`; typical: `command` without `changed_when`, `copy` with timestamps, `password_hash` without salt, `async` + `poll: 0` (see 4.08) |
| `[WARNING]: Module invocation had junk after the JSON data: ]3008;...` with `async` tasks | a terminal escape sequence (OSC 3008, systemd's shell-context marker) ends up in the output of the background job | harmless - the result itself is parsed correctly; ignore it |
| Clock in the control node is off by 1-2 h | container runs on UTC | start via `./lab.sh` / `.\lab.ps1` (detects the host time zone; not under Windows PowerShell 5.1, where `lab.ps1` uses `UTC`) or set `LAB_TZ=Europe/Berlin` (PowerShell: `$env:LAB_TZ = 'Europe/Berlin'`); then `docker compose up -d --force-recreate control`. Targets use UTC on purpose |
| Docker DNS broken inside a target (`apt`/`dnf` cannot resolve) | `nft flush ruleset` or a restarted nftables service | `./lab.sh reset <host>`; see 4.07 |
| `No package matching '...' is available` on `debian`/`ubuntu` | the images ship without an apt package index (`/var/lib/apt/lists` is empty) | refresh it before installing (`ansible.builtin.apt: update_cache: true`, `changed_when: false`). Careful: `cache_valid_time` alone judges the age by the mtime of `/var/lib/apt/lists` and treats the empty index as fresh - the reference solutions first look for `*_Packages*` files |

## Useful commands

```bash
./lab.sh ps                         # container state
./lab.sh logs rocky                 # boot log of a target
docker compose exec rocky bash      # root shell in a target (bypasses SSH - for debugging only)
ansible targets -m ansible.builtin.raw -a 'uptime'   # works even without Python
ansible-playbook playbook.yml -vvv   # verbose connection details
```
