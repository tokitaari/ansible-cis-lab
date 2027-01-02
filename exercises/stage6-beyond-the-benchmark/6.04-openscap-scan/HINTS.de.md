# 6.04 - OpenSCAP: vier Hosts scannen und die Ergebnisse beurteilen

## Hinweis 1

Mach einen Host von Hand, bevor du ein Play schreibst: `ssh` brauchst du nicht, `ansible debian -b -m ...` oder eine erste Fassung von `site.yml` mit `--limit debian` genügt. Du brauchst vier Dinge in dieser Reihenfolge: die Pakete, ein Verzeichnis für die Dateien des Scans, den Data Stream, wo kein Paket ihn liefert, und den Scan selbst. Sieh dir die Ausgabe von `oscap xccdf eval` an - Titel, Regel und Ergebnis je Regel - und den Exit-Code. Danach nimm rocky und vergleiche. Lektion L21 erklärt, was du dort siehst.

## Hinweis 2

- Leg Pakete, Pfad des Data Streams und Profil jedes Hosts in ein Dictionary und wähle den Eintrag mit `inventory_hostname`. Nur debian und ubuntu brauchen die Kopie.
- debian und ubuntu kommen ohne Paketindex: Aktualisiere ihn zuerst, wie in 3.03. `cache_valid_time` allein hilft auf einem frischen Image nicht.
- Exit-Codes von `oscap xccdf eval`: 0 = keine ausgewählte Regel nicht bestanden, 2 = mindestens eine nicht bestanden, 1 = der Scan selbst ist gescheitert. `command` behandelt alles außer 0 als Fehler.
- Der Scan schreibt jedes Mal dieselben Dateien und ändert keine Einstellung: `changed_when: false` am Scan und an den `fetch`-Tasks. `flat: true` ergibt die Dateinamen aus den Anforderungen.
- Zähle aus `scan_run.stdout`, nicht aus `stdout_lines`: `oscap` schreibt `Result`, einen Wagenrücklauf, einen Tabulator und dann den Zustand, und Ansible trennt Zeilen auch am Wagenrücklauf. `\s+` in einem regulären Ausdruck deckt alles ab.
- `community.general.counter` macht aus einer Liste ein Dictionary mit Anzahlen. Ein Zustand, der nicht vorkommt, ist kein Schlüssel - nimm `default(0)`.
- `summary.json` braucht die Werte aller Hosts: ein Task, `run_once`, `delegate_to: localhost`, `become: false`, mit `hostvars`.

## Hinweis 3

Gerüst - fülle jedes `"..."` aus und ersetze die Kommentare durch Tasks.

```yaml
---
- name: Exercise 6.04 - Scan with OpenSCAP
  hosts: debian:ubuntu:fedora:rocky
  gather_facts: false
  become: true
  vars:
    scan_dir: /var/tmp/lab-openscap
    scan_hosts:
      debian:
        packages: ["..."]
        push: "..."                      # die Datei im Control-Node, nur debian und ubuntu
        datastream: "..."                # der Pfad auf dem Host
        profile: "..."
      # ubuntu, fedora, rocky
    scan: "{{ scan_hosts[inventory_hostname] }}"
    scan_profile: "{{ scan.profile }}"
  tasks:
    # Paketindex (debian, ubuntu), Pakete, Verzeichnis (Mode!), Kopie des Data Streams
    - name: Scan
      ansible.builtin.command:
        argv: [oscap, xccdf, eval, --profile, "{{ scan_profile }}", "..."]
      register: scan_run
      check_mode: false                  # auch in einem Lauf mit --check scannen
      changed_when: false
      failed_when: "..."

    # results.xml und report.html holen

    - name: Count the results per state
      ansible.builtin.set_fact:
        scan_counts: "{{ scan_run.stdout | regex_findall('...', multiline=True) | community.general.counter }}"

    # scan_summary je Host (evaluated, verdict), dann summary.json einmal für alle Hosts
```

Musterlösung: `lab solution 6.04`.
