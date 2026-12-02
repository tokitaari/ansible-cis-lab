# 6.03 - Execution Environment: the control node as an image

*[Deutsch](README.de.md)*

| Stage | Difficulty | Time | CIS reference | Hosts |
|---|---|---|---|---|
| Stage 6 - Beyond the benchmark | ★★★★☆ | ~90 min | - (-) | `targets` |

**Concepts:** `execution environment`, `ansible-builder`, `build context`, `base image`, `reproducible control node`

## Goal

Describe the lab's control node as an execution environment - the same ansible-core, the same collections, the same Python package that matters - build it into a container image with `ansible-builder` and Docker, and run a playbook in that image against the eight targets.

## Background

Every run so far depended on what is installed in the control node: `control/requirements.txt`
pins ansible, ansible-core and the tools. On a colleague's laptop, in a CI job or on AWX the
same playbook meets other versions. An *execution environment* (EE) puts the control node into
a container image: whoever runs the image runs the same Ansible. Lesson L20 explains EEs and
`ansible-builder`; read it first.

`ansible-builder` is installed in the control node, but there is no container runtime there.
So the work is split: in the control node you write `execution-environment.yml` and let
`ansible-builder create` turn it into a *build context* (a `Dockerfile` and its files); on the
host Docker builds the image from that context and runs it. `./lab.sh` does the host part:

| Command (on the host, in the lab directory) | What it does |
|---|---|
| `./lab.sh ee build` | builds `work/6.03/context` into the image `ansible-cis-lab/ee:latest` (Compose service `ee`, profile `ee`) |
| `./lab.sh ee run <command>` | runs the command in a new container of that image, on the lab network, with the lab's SSH key and `ansible.cfg`, in the lab directory you are in |

`lab start 6.03` copies a `site.yml`. It only reads the targets (facts) and writes
`ee-run.json` next to itself: the ansible-core, Python, operating system and collection
versions of the controller that ran it, and the distribution of every target. That report is
how the check sees inside the image.

## Requirements

- [ ] `/lab/work/6.03/execution-environment.yml` uses schema version 3 and an RPM-based base image (Fedora, CentOS Stream, Rocky, AlmaLinux or UBI) that brings Python 3.13 or newer.
- [ ] It pins exactly the versions of this control node: `ansible-core`, the collections `ansible.posix` and `community.general`, and the Python package `cryptography`. Read them in the control node; do not copy them from this README.
- [ ] The image can reach the targets: everything Ansible needs to connect over SSH is in it.
- [ ] `/lab/work/6.03/context/` was written by `ansible-builder create` from the current version of the definition.
- [ ] `ee-run.json` was written by `site.yml` running inside the image built from that context, after the last `create`: a controller that is not this control node, the same versions, facts from all eight targets.
- [ ] `lab check 6.03` passes.

## How to work

In the control node (`./lab.sh shell`):

```bash
lab start 6.03            # creates /lab/work/6.03/ with site.yml
cd /lab/work/6.03
ansible --version; ansible-galaxy collection list; pip show cryptography   # the versions to pin
vim execution-environment.yml
ansible-builder create    # writes context/ - again after every change of the definition
```

On the host, in the lab directory (a second terminal):

```bash
./lab.sh ee build                                          # the first build takes 2-3 min
./lab.sh ee run ansible-playbook work/6.03/site.yml
./lab.sh ee run ansible --version                          # any command runs in the image
```

Back in the control node: `cat ee-run.json`, then `lab check 6.03` (~15 s).

The first build downloads the Fedora base image and the packages (PyPI, Galaxy); the image
takes about 530 MB. A Galaxy download sometimes ends with `Connection reset by peer`:
`./lab.sh ee build` then tries again, up to three times. When you are done,
`docker image rm ansible-cis-lab/ee:latest` frees the space.

Stuck? `lab hint 6.03 1` (gentle) ... `lab hint 6.03 3` (almost the answer).  
Passed? Read `lab explain 6.03` - it covers pitfalls and real-world notes.
The exercise only reads the targets; nothing to reset.

## Bonus (optional)

- Put the callback of 6.02 into the image: copy `cis_report.py` into the build context with `additional_build_files` and to `/usr/share/ansible/plugins/callback/` with an `additional_build_steps` step. Run `site.yml` of 6.02 in the image with the callback enabled - this is how a plugin reaches AWX or Automation Platform.
- The build log still shows a `CryptographyDeprecationWarning` although the image has the pinned version. Find the stage that prints it and make it go away with an `append_base` step.
- Run `ansible-builder create --output-filename Containerfile` and compare: why does the lab's control node write a `Dockerfile` without that option?
- Look at the layers with `docker history ansible-cis-lab/ee:latest`: which step makes the image big, and what does the base image contribute?
