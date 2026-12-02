# 6.03 - Execution Environment: the control node as an image

## Hint 1

Work from the outside in. First the versions: `ansible --version` names ansible-core, `ansible-galaxy collection list ansible.posix` the collection (one name per call; the first path listed is the one in use), `pip show cryptography` the package. Then the file: L20 shows the sections of a version 3 definition - `images.base_image`, `dependencies` with `ansible_core`, `ansible_runner`, `galaxy`, `python` and `system`. Run `ansible-builder create` and read `context/Dockerfile` before you build: it shows what ends up in the image. The base image must come with `dnf` (or `microdnf`) - Debian, Ubuntu and Alpine fail - and with a Python that ansible-core 2.22 accepts.

## Hint 2

- `package_pip` is handed to pip as words: write `ansible-core==<version>` without spaces.
- `ansible_runner` is not optional for the build: the final stage checks that `ansible-runner` is installed.
- `galaxy` takes the same format as a `requirements.yml` (`collections:` with `name` and `version`); without a version you get the newest release, not the control node's.
- `python` is a list of pip requirements. Without a pin for `cryptography`, pip installs the newest one together with ansible-core.
- `system` is a list in bindep format, e.g. `<package> [platform:rpm]`. Ask yourself what the base image lacks to open an SSH connection.
- `./lab.sh ee run ansible targets -m ansible.builtin.ping` is a quick connection test. `No user exists for uid ...` comes from the image's user setup: use `./lab.sh ee run`, it sets it up.
- After every change: `ansible-builder create`, `./lab.sh ee build`, `./lab.sh ee run ...` - the check compares the times of the three files.

## Hint 3

Skeleton - fill in every `"..."` with what you read in the control node.

```yaml
---
version: 3
images:
  base_image:
    name: "..."                  # RPM-based, Python >= 3.13
dependencies:
  python_interpreter:
    package_system: python3
    python_path: /usr/bin/python3
  ansible_core:
    package_pip: "..."           # ansible-core==<version>
  ansible_runner:
    package_pip: "..."           # ansible-runner, pinned
  galaxy:
    collections:
      - name: ansible.posix
        version: "..."
      - name: community.general
        version: "..."
  python:
    - "..."                      # cryptography==<version>
  system:
    - "..."                      # the SSH client, in bindep format
```

Reference: `lab solution 6.03`.
