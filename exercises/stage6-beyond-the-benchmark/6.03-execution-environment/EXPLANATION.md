# 6.03 - Execution Environment: the control node as an image: Explanation

### What the check verifies
`lab check 6.03` runs `check.sh` in the control node. It cannot see Docker images, so it
compares three files with the control node itself - the expected values are read there, not
written into the check. Then `lab` runs `site.yml` once with `--check` in the control node
(`idempotency: true`; `localhost` is not counted).

1. **The definition** (`execution-environment.yml` or `.yaml`): `version: 3`; a base image whose
   name says Fedora, CentOS, Rocky, AlmaLinux, UBI or an Automation Platform image;
   `dependencies.ansible_core.package_pip` exactly `ansible-core==<this control node's
   version>`; `dependencies.galaxy` (inline, a multi-line string or a file next to the
   definition) lists `ansible.posix` and `community.general` with the versions of the first
   collection path of `ansible-galaxy collection list`; `dependencies.python` (a list or a file)
   pins `cryptography` once, to the installed version.
2. **The build context:** `context/Dockerfile` or `context/Containerfile` is newer than the
   definition, and its `ARG ANSIBLE_INSTALL_REFS` contains the core pin.
3. **The run:** `ee-run.json` is newer than that file; its controller is not the control node's
   distribution (Debian); `controller_core` and both collection versions equal the control
   node's; every target of the inventory has facts.

Not checked: the image itself (only its report), `ansible_runner` and the `system` list (the
build fails without them, see below), the base image's Python version (ansible-core does not
install without 3.13). Measured with the reference: the check ~15 s, `tools/run-solutions.sh
6.03` 68-73 s on WSL2 (with reset, 0.02, two host steps of 13-17 s from the layer cache).

### How it works

#### Two halves: `create` in the control node, `build` on the host
`ansible-builder build` runs `create` and then a container runtime. In the control node it
stops with `podman: not installed, docker: not installed`. `ansible-builder create` needs no
runtime (0.7-0.9 s measured): it writes the build context - `Dockerfile`, `_build/` with
`requirements.yml`, `requirements.txt`, `bindep.txt` and the scripts that run during the build.
Docker on the host builds that directory; `./lab.sh ee build` is `docker compose --profile ee
build ee`, and the Compose service `ee` points at `work/6.03/context`. The file name follows the
runtime builder believes in: `podman` if `podman` is on the `PATH`, otherwise `docker` - so the
control node writes `Dockerfile`, a machine with Podman `Containerfile`; `--output-filename`
overrides it.

#### Four stages
The `Dockerfile` has four stages. *base* installs Python, pip (`ensurepip`), ansible-core and
ansible-runner; *galaxy* installs the collections; *builder* collects the Python and system
requirements of your definition and of the collections and builds wheels; *final* installs
them on top of *base*, makes `/etc/passwd` group-writable, creates `/runner` and sets `USER 1000`
and the entrypoint `/opt/builder/bin/entrypoint dumb-init`. Measured: 160 s without cache; per
step (another build) the longest were `dnf install python3` (18 s), the collection install
(24 s), the wheel build (22 s) and the final install (24 s). The image is 529 MB, of which the Fedora layer is 204 MB.

#### Why Fedora 44
builder supports only RPM images with `dnf` or `microdnf`. ansible-core 2.22 requires Python
3.13 or newer on the controller (`Requires-Python: >=3.13`); EL 10 images ship 3.12. Fedora 44
has Python 3.14.10 and is the release of the lab's fedora target, so the two move to Fedora 45
together. The image contains no SSH client: `openssh-clients [platform:rpm]` in `system` adds it
(OpenSSH 10.2p1 measured).

#### The user in the image
The image runs as uid 1000, group 0. `./lab.sh ee run` starts it as your `LAB_UID:LAB_GID`, so
that `ee-run.json` belongs to you, plus the supplementary group 0 (`group_add`). Without that
group the entrypoint cannot write `/etc/passwd` (`EP_WARN: uid 1000 is missing from
/etc/passwd`), `HOME` becomes `/tmp`, and `ssh` refuses to start: every target `UNREACHABLE`
with `No user exists for uid 1000` (measured). The run also mounts the lab directory at `/lab`,
the key volume at `/lab-keys` and sets `ANSIBLE_CONFIG`, so inventory, key and `ansible.cfg`
are the control node's.

#### The pins
pip installs ansible-core with its dependencies; without a pin it takes the newest
`cryptography`. With 51.0.0 every `ansible` call of ansible-core 2.22.1 prints
`CryptographyDeprecationWarning: DSA is deprecated` (measured); the control node pins 50.0.2
since this exercise. The pin in `dependencies.python` reaches the final image, but the *galaxy*
stage still runs on *base* with 51.0.0 - the warning stays in the build log. Collections without
a version get the newest release from Galaxy, which may differ from the control node's.

### Per-family notes

The image runs the same play on all eight targets; only facts are read, so the families differ
only in what they report (measured):

| os_family | Hosts | Reported by the run in the image |
|---|---|---|
| Debian | debian, ubuntu | Debian 13.8, Ubuntu 26.04 |
| RedHat | rocky, alma, fedora | Rocky 10.3, AlmaLinux 10.3, Fedora 44 |
| Suse | opensuse | openSUSE Leap 16.0 |
| Alpine | alpine | Alpine 3.24.4 - only after 0.02; without Python fact gathering fails and the report says `unreachable` |
| Archlinux | arch | Archlinux with a build number as version (`20261129.0.632636`) |

### Pitfalls and measured facts

| Symptom | Cause | Fix |
|---|---|---|
| `podman: not installed, docker: not installed` | `ansible-builder build` in the control node | `create` there, `./lab.sh ee build` on the host |
| `no ./work/6.03/context/Dockerfile` | `create` not run, or run elsewhere | `ansible-builder create` in `/lab/work/6.03` |
| `Invalid requirement: '=='` in the build | `package_pip: ansible-core == 2.22.1` - the value is split into words | no spaces |
| `Failed to download collection tar ... Connection reset by peer` | a Galaxy download broke off | `./lab.sh ee build` tries three times; run it again |
| Every target `UNREACHABLE`, `No user exists for uid 1000` | the image started without group 0 (`docker run --user`) | `./lab.sh ee run`, or `--group-add 0` |
| `CryptographyDeprecationWarning: DSA is deprecated` on every run | `cryptography` 51 in the image | pin the control node's version |
| The warning in the build log only | the *galaxy* stage uses *base*, before the pin | harmless; bonus: an `append_base` step |
| check: `the controller was 'Debian ...'` | `site.yml` ran in the control node | `./lab.sh ee run` on the host |
| check: `... is older than ...` | a step after a change was left out | `create`, `ee build`, `ee run` - in this order |
| ansible-lint on a definition with `version: 7`: `$.dependencies.galaxy ... is not of type 'string'` | the schema has alternatives and reports the wrong branch | read the message as "the file does not match the schema" |

### Real-world notes
- AWX and Ansible Automation Platform run every job in an EE: the image, not the controller
  host, decides about ansible-core, collections and Python packages. A plugin like the callback
  of 6.02 must be in the image or next to the playbook.
- Pin everything you rely on, also indirect Python packages that print or break, and rebuild
  on purpose: an unpinned rebuild is a new control node.
- Tag images with a version (`ee:2026.12.1`) and keep the definition in Git; `latest` tells
  nobody which run used which Ansible.
- Red Hat publishes supported EEs (`ee-minimal`, `ee-supported`) as base images; they need a
  registry login and use `microdnf` (`options.package_manager_path`).
- `ansible-navigator run --eei <image>` runs playbooks in an EE on a workstation with Podman or
  Docker and is the tool the builder documentation pairs with EEs; the lab's `./lab.sh ee run`
  does the same job with Compose.

### Further reading
- Lesson [L20 - Execution environments](../../../docs/lessons/L20-execution-environments.md): what an EE contains, the definition file, the stages, the build and the run - the concepts before this exercise.
- Exercise [6.02 - Own plugins](../6.02-own-plugins/README.md): the callback the bonus puts into the image.
- [Ansible Builder documentation](https://docs.ansible.com/projects/builder/en/latest/) - the version 3 definition, `create` and `build`, base image requirements.
- [Getting started with execution environments](https://docs.ansible.com/projects/ansible/latest/getting_started_ee/index.html) - building and running an EE.

## Reference solution

Show it with `lab solution 6.03`, apply it with `lab solve 6.03`: it runs `ansible-builder
create` with the reference definition into `/lab/work/6.03/context` and prints the two host
commands; build and run on the host. It changes nothing on the targets.
