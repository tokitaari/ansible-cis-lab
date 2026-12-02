# L20 - Execution environments: the control node as a container image

*[Deutsch](L20-execution-environments.de.md)*

| Exercises | CIS sections | Reading time | Builds on |
|---|---|---|---|
| 6.03 | - | ~20 min | L00, L19 |

A playbook is only half of a run; the other half is the control node that runs it - its Python,
its ansible-core, its collections, the Python packages behind them, the SSH client. On your
laptop, in a CI job and on AWX these differ, and the same playbook behaves differently or not at
all. An *execution environment* (EE) packs that half into a container image: whoever starts the
image starts the same control node. This lesson shows what goes into an EE, how `ansible-builder`
turns a short YAML file into an image, and how the lab builds and runs it.

## Learning goals

After this lesson you can ...

- [ ] name the parts of a control node that an execution environment fixes, and where EEs are used
- [ ] read and write a version 3 definition file for `ansible-builder`
- [ ] explain the difference between `ansible-builder create` and `build`, and what the build context contains
- [ ] follow the four build stages and say where collection dependencies come from
- [ ] build and run an EE in the lab, and say what `./lab.sh ee run` adds to a plain `docker run`
- [ ] predict what an unpinned dependency, a non-RPM base image or a missing passwd entry does to a build or a run

## Theory

### What an execution environment contains

Run this in the control node:

```bash
ansible --version
ansible-galaxy collection list community.general
```

The first command names the pieces of a control node: the ansible-core version, the Python that
runs it (`python version`), and where modules and collections are found. The second shows one
collection and the path it comes from. In the lab these come from `control/Dockerfile` and
`control/requirements.txt` - the control node already is a container. What it is not is
*portable*: it is built for this lab, with a shell, editors and the `lab` command.

An execution environment is a container image with a fixed layout made for running automation:

| Part | In an EE |
|---|---|
| Python | from the base image or installed by the build (`python_interpreter`) |
| ansible-core | a pinned pip package (`ansible_core`) |
| ansible-runner | the wrapper AWX and navigator use to start a run inside the image (`ansible_runner`) |
| collections | installed into `/usr/share/ansible/collections` (`galaxy`) |
| Python packages | your list plus what the collections declare (`python`) |
| system packages | RPM packages in bindep format, e.g. an SSH client (`system`) |
| the user | uid 1000, group 0, home `/runner` - any uid works through the entrypoint |

AWX and Ansible Automation Platform run every job in an EE; `ansible-navigator` runs playbooks
in one on a workstation; a CI pipeline can do the same with plain `docker run`. The playbook, the
inventory and the keys are not in the image - they are mounted or copied in for the run.

### The definition file

`ansible-builder` reads `execution-environment.yml`. Version 3 of its schema has seven top-level
keys; four of them carry almost every EE: `version`, `images`, `dependencies`, `options`. An
example for an EE with the collection `ansible.utils`:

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

- `version: 3` is required: without it builder assumes the old schema 1, and versions 1 and 2
  are deprecated since builder 3.2.
- `images.base_image.name` is the image to start from. builder installs packages with `dnf` or
  `microdnf`, so only RPM-based images work - Fedora, CentOS Stream, Rocky, AlmaLinux, UBI.
  Debian, Ubuntu and Alpine fail.
- `ansible_core` and `ansible_runner` take a `package_pip` value that goes to pip as it is.
  Without a version pip takes the newest.
- `galaxy` takes the content of a `requirements.yml` - inline as here, as a multi-line string,
  or the name of a file next to the definition. The same holds for `python` (pip requirements)
  and `system` (bindep lines).
- `options` sets details of the image, e.g. `package_manager_path: /usr/bin/microdnf` for images
  without `dnf`, `user`, `workdir` or `tags` (the latter only for `ansible-builder build`).

Save the example as `/lab/work/l20/execution-environment.yml` in the control node for the next
sections.

### From the definition to the image: `create`, the context, four stages

`ansible-builder build` does two things: it writes a *build context* and then calls a container
runtime to build it. `ansible-builder create` does only the first:

```bash
cd /lab/work/l20
ansible-builder create
find context -type f | sort
grep -n '^FROM' context/Dockerfile
```

The context holds a `Dockerfile` and `_build/`: `requirements.yml` with your collections and the
scripts that run during the build. A `requirements.txt` or `bindep.txt` appears only when the
definition has `python` or `system` entries - this example has neither. The four `FROM` lines are
the four stages:

1. **base** - the base image plus Python, pip (`ensurepip`), ansible-core and ansible-runner.
2. **galaxy** - `ansible-galaxy collection install` from `requirements.yml`.
3. **builder** - reads the requirements of the installed collections (*introspection*: their
   `requirements.txt` and `bindep.txt`, or the files their `meta/execution-environment.yml`
   names), merges them with yours and builds wheels.
4. **final** - starts again from *base*, copies the collections and installs the wheels and
   system packages, then sets up `/runner`, the user and the entrypoint.

So you do not list what a collection needs: `ansible.utils` 6.1.1 declares `netaddr`,
`jsonschema`, `textfsm`, `ttp` and `xmltodict` in its `requirements.txt`, and the builder stage
installs them. System requirements count only without a profile: a bindep line such as
`gcc-c++ [doc test platform:rpm]` (also in `ansible.utils`) is for its tests and stays out.

The context has a fixed name per runtime: `Dockerfile` for Docker, `Containerfile` for Podman.
builder picks the runtime it finds - `podman` if it is on the `PATH`, else `docker` - so the
lab's control node writes `Dockerfile`; `--output-filename` chooses the name yourself.

### Building and running in the lab

The control node has no container runtime: `ansible-builder build` stops there with `podman:
not installed, docker: not installed`. The lab therefore splits the work: `create` in the control
node, build and run with Docker on the host. `compose.yaml` has a service `ee` with the profile
`ee` - `./lab.sh up` neither starts nor builds it - and `./lab.sh` drives it:

| On the host | Does |
|---|---|
| `./lab.sh ee build` | `docker compose --profile ee build ee` from `work/6.03/context`, up to three attempts |
| `./lab.sh ee run <cmd>` | `docker compose run --rm` of that image with `<cmd>`, in the lab directory you are in |

Two variables point both commands elsewhere: `LAB_EE_CONTEXT` (the context) and `LAB_EE_IMAGE`
(the image name). Build the example as its own image, on the host in the lab directory:

```bash
LAB_EE_CONTEXT=./work/l20/context LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee build
LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee run ansible-galaxy collection list ansible.utils
LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee run ansible localhost -m ansible.builtin.debug -a "msg={{ '10.1.2.0/24' | ansible.utils.ipaddr('size') }}"
LAB_EE_IMAGE=ansible-cis-lab/ee:l20 ./lab.sh ee run id
```

The first build downloads the Fedora image and every package; plan two to three minutes and
about half a gigabyte. The filter answers `256` - `netaddr` came with the collection. `id`
shows who runs inside: your host uid, your group and group 0.

`./lab.sh ee run` adds what a plain `docker run` of the image lacks: the lab network (the
targets by name), the SSH key volume at `/lab-keys`, the lab directory at `/lab`,
`ANSIBLE_CONFIG=/lab/ansible/ansible.cfg` - so inventory and settings are the control node's -
and the user `LAB_UID:LAB_GID` with the extra group 0. `docker image rm ansible-cis-lab/ee:l20`
removes the example again.

### Users, pins and changes nobody asked for

**The user.** The image's `USER` is 1000, its group 0. A container started with another uid
has no entry in `/etc/passwd`; the entrypoint adds one, and the build made `/etc/passwd`
writable for group 0. Started as `--user 1000:1000` without group 0, the entrypoint warns
`EP_WARN: uid 1000 is missing from /etc/passwd, which is not writable` and `HOME` becomes `/tmp`.
Most commands still run - `ssh` does not: it stops with `No user exists for uid 1000`, and every
target is unreachable. That is why the Compose service adds `group_add: ["0"]`.

**The pins.** `ansible_core` pins ansible-core, but pip installs its dependencies at their
newest version. ansible-core 2.22.1 with `cryptography` 51.0.0 prints
`CryptographyDeprecationWarning: DSA is deprecated` on every command - run `ansible --version` in
the example image and you see it. The control node pins `cryptography` in
`control/requirements.txt` for this reason; an EE that should behave like it needs the same pin.
The same holds for collections: without `version`, Galaxy delivers the newest release.

**The tag.** `latest` names the last build, not a state. An image that a team or a platform
uses gets a version in its tag, and the definition goes into Git next to the playbooks.

### Where EEs run

- **AWX and Ansible Automation Platform** pull the EE named in a job template and run the job
  in it with `ansible-runner`. Everything the playbook needs from the controller - collections,
  Python packages, plugins such as the callback of L19 - must be in the image (or next to the
  playbook in the project).
- **ansible-navigator** is the command-line tool for EEs: `ansible-navigator run site.yml --eei
  <image>` starts the image with Podman or Docker and mounts the project. It needs a container
  runtime too, so the lab uses `./lab.sh ee run` instead.
- **CI** can run `docker run <image> ansible-playbook ...` like any other container. The image
  ends the "works on my machine" question for the controller side.

An EE is still ansible-core: the secret masking of L12 and every deprecation of the core version
apply inside it in the same way.

## CIS background

No recommendation of the benchmark asks for an execution environment. It belongs to the other
side of the work: the tool that enforces the benchmark. An audit report is evidence only when you
can say what produced it - which ansible-core, which collections, which role version - and when
the run can be repeated. A pinned EE plus the role's Git tag is that statement.

The same supply-chain questions as in [L16](L16-package-signatures.md) for packages apply to the
image: where does the base image come from, and who signed it? builder can verify image
signatures with Podman (`--container-policy signature_required`) and collection signatures from
Galaxy (`--galaxy-keyring`). The lab does neither; a production EE pipeline should.

## Platform differences

An EE has two kinds of platforms: the one it is built on, and the targets it manages.

| os_family | As base image of an EE (ansible-builder 3.2) | As target of an EE |
|---|---|---|
| Debian | not supported - no `dnf` | like from the control node |
| RedHat | supported; ansible-core 2.22 needs Python 3.13 or newer - Fedora 44 has 3.14.10, EL 10 has 3.12 | like from the control node |
| Suse | not supported - `zypper` | like from the control node |
| Alpine | not supported - `apk` | needs Python on the target (0.02), as from the control node |
| Archlinux | not supported - `pacman` | like from the control node |

The targets do not notice where the controller runs: they see an SSH login with the same key.

### In the lab containers

The control node is a container without a container runtime - Docker on the host builds and
runs the EE, and the container joins the lab network like the control node - measured on WSL2
with Docker 29.9, no extra settings. The image of 6.03 takes about 530 MB; the build needs
internet access to the Fedora registry, PyPI and Galaxy.

## Pitfalls

| Symptom | Cause | Fix |
|---|---|---|
| `podman: not installed, docker: not installed` | `ansible-builder build` in the control node | `ansible-builder create` there, build on the host |
| The build stops at `dnf` or a package manager is missing | a Debian, Ubuntu or Alpine base image | an RPM-based image, or `package_manager_path` for `microdnf` |
| ansible-core does not install in the base stage | the base image's Python is older than 3.13 | a base image with Python 3.13 or newer |
| `Invalid requirement: '=='` | `package_pip` with spaces around `==` - the value is split into words | write the requirement without spaces |
| `Failed to download collection tar ... Connection reset by peer` | a Galaxy download broke off | build again: the layer cache keeps the finished stages |
| `No user exists for uid ...` from `ssh` | container started with a uid outside group 0 | start it with group 0 (`./lab.sh ee run` does) |
| A warning on every `ansible` command in the image | an unpinned indirect dependency (`cryptography`) | pin it in `dependencies.python` |
| The image has other collection versions than expected | no `version` in `galaxy` | pin every collection |

## Exercises

| Exercise | What this lesson prepares |
|---|---|
| [6.03](../../exercises/stage6-beyond-the-benchmark/6.03-execution-environment/README.md) | the definition file, `create` and the build context, the base image rules, pins, building and running on the host |

Start an exercise with `lab start <id>`; `lab show <id>` prints its README.

## Self-check

1. Why does an EE need `ansible-runner`, although you run `ansible-playbook` in it yourself?

   <details><summary>Answer</summary>

   AWX, Automation Platform and ansible-navigator do not call `ansible-playbook` directly: they
   start the image and hand the job to `ansible-runner`, which runs Ansible and reports events
   and artifacts back. builder's final stage checks that it is installed. A plain
   `docker run ... ansible-playbook` does not use it.

   </details>

2. A colleague's definition uses `python:3.13-slim` as base image, the image of the lab's
   control node. What happens, and what would you change?

   <details><summary>Answer</summary>

   The build fails: builder installs packages with `dnf` or `microdnf`, and a Debian-based image
   has neither. Use an RPM-based image whose Python is new enough for the ansible-core you pin -
   for ansible-core 2.22 at least Python 3.13, e.g. Fedora 44.

   </details>

3. You changed a collection version in `execution-environment.yml` and ran `./lab.sh ee build`.
   The image still has the old version. Why?

   <details><summary>Answer</summary>

   Docker builds the context, not the definition. Without `ansible-builder create` after the
   change, `context/_build/requirements.yml` still holds the old version - and the layer cache
   reuses the old galaxy stage. Run `create`, then build.

   </details>

4. Your definition lists only `ansible.utils`, yet `netaddr` is in the image. Where did it come
   from, and how could you keep such a package out?

   <details><summary>Answer</summary>

   From introspection in the builder stage: `ansible.utils` declares `netaddr` in its
   `requirements.txt`, and builder installs the requirements of every collection. To keep one
   out, `dependencies.exclude.python` lists it (or `all_from_collections` a whole collection) -
   then the collection's plugins that need it fail.

   </details>

5. The same image runs fine with `./lab.sh ee run` but reaches no target with `docker run
   --user 1000:1000 ...` on the lab network. What is missing?

   <details><summary>Answer</summary>

   Group 0. The entrypoint cannot add uid 1000 to `/etc/passwd`, which only group 0 may write,
   and `ssh` refuses to start without a passwd entry (`No user exists for uid 1000`). Add
   `--group-add 0`, or start the image as `1000:0`.

   </details>

## Further reading

- Exercise [6.03](../../exercises/stage6-beyond-the-benchmark/6.03-execution-environment/README.md) - build the lab's control node as an EE.
- [L19 - Own plugins](L19-own-plugins.md) - the plugins an EE has to carry to AWX.
- [L12 - Secrets with Ansible Vault](L12-secrets-with-ansible-vault.md) - the masking that works the same inside an EE.
- [Ansible Builder documentation](https://docs.ansible.com/projects/builder/en/latest/) - the version 3 definition, the CLI, base images, collection dependencies.
- [Getting started with execution environments](https://docs.ansible.com/projects/ansible/latest/getting_started_ee/index.html) - building and running EEs.
- [Ansible Navigator documentation](https://docs.ansible.com/projects/navigator/) - running playbooks in an EE.
- [Glossary](../GLOSSARY.md) - terms of this lesson: ansible-builder, ansible-navigator, bindep, build context, execution environment
