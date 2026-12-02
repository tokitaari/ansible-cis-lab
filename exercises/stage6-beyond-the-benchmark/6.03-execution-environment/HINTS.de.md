# 6.03 - Execution Environment: der Control-Node als Image

## Hinweis 1

Arbeite von außen nach innen. Zuerst die Versionen: `ansible --version` nennt ansible-core, `ansible-galaxy collection list ansible.posix` die Collection (ein Name je Aufruf; der zuerst genannte Pfad ist der, der genutzt wird), `pip show cryptography` das Paket. Dann die Datei: L20 zeigt die Abschnitte einer Definition mit Version 3 - `images.base_image`, `dependencies` mit `ansible_core`, `ansible_runner`, `galaxy`, `python` und `system`. Führe `ansible-builder create` aus und lies `context/Dockerfile`, bevor du baust: Es zeigt, was im Image landet. Das Basis-Image muss `dnf` (oder `microdnf`) mitbringen - Debian, Ubuntu und Alpine scheitern - und ein Python, das ansible-core 2.22 akzeptiert.

## Hinweis 2

- `package_pip` wird pip als Wörter übergeben: Schreib `ansible-core==<Version>` ohne Leerzeichen.
- `ansible_runner` ist für den Build nicht optional: Die letzte Stufe prüft, ob `ansible-runner` installiert ist.
- `galaxy` nimmt dasselbe Format wie eine `requirements.yml` (`collections:` mit `name` und `version`); ohne Version bekommst du das neueste Release, nicht das des Control-Nodes.
- `python` ist eine Liste von pip-Anforderungen. Ohne Pin für `cryptography` installiert pip zusammen mit ansible-core das neueste.
- `system` ist eine Liste im bindep-Format, z. B. `<Paket> [platform:rpm]`. Frag dich, was dem Basis-Image fehlt, um eine SSH-Verbindung zu öffnen.
- `./lab.sh ee run ansible targets -m ansible.builtin.ping` ist ein schneller Verbindungstest. `No user exists for uid ...` kommt von der Benutzer-Einrichtung im Image: Nimm `./lab.sh ee run`, es richtet sie ein.
- Nach jeder Änderung: `ansible-builder create`, `./lab.sh ee build`, `./lab.sh ee run ...` - der Check vergleicht die Zeiten der drei Dateien.

## Hinweis 3

Gerüst - fülle jedes `"..."` mit dem, was du im Control-Node abgelesen hast.

```yaml
---
version: 3
images:
  base_image:
    name: "..."                  # RPM-basiert, Python >= 3.13
dependencies:
  python_interpreter:
    package_system: python3
    python_path: /usr/bin/python3
  ansible_core:
    package_pip: "..."           # ansible-core==<Version>
  ansible_runner:
    package_pip: "..."           # ansible-runner, gepinnt
  galaxy:
    collections:
      - name: ansible.posix
        version: "..."
      - name: community.general
        version: "..."
  python:
    - "..."                      # cryptography==<Version>
  system:
    - "..."                      # der SSH-Client, im bindep-Format
```

Musterlösung: `lab solution 6.03`.
