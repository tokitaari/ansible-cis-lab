# 6.04 - OpenSCAP: scan four hosts and judge the results

## Hint 1

Do one host by hand before you write a play: `ssh` is not needed, `ansible debian -b -m ...` or a first version of `site.yml` with `--limit debian` is enough. You need four things in this order: the packages, a directory for the files of the scan, the data stream where no package has it, and the scan itself. Look at the output of `oscap xccdf eval` - a title, a rule and a result per rule - and at its exit code. Then do rocky, and compare. Lesson L21 explains what you see there.

## Hint 2

- Put packages, data stream path and profile of each host into one dictionary and pick the entry with `inventory_hostname`. Only debian and ubuntu need the copy.
- debian and ubuntu ship without a package index: refresh it first, as in 3.03. `cache_valid_time` alone does not help on a fresh image.
- Exit codes of `oscap xccdf eval`: 0 = no rule ended with `fail`, `error` or `unknown`, 2 = at least one did, 1 = the scan itself failed. `command` treats everything but 0 as an error.
- The scan writes the same files every time and changes no setting: `changed_when: false` on the scan and on the `fetch` tasks. `flat: true` gives you the file names of the requirements.
- Count from `scan_run.stdout`, not from `stdout_lines`: `oscap` writes `Result`, a carriage return, a tab and then the state, and Ansible splits lines at the carriage return too. `\s+` in a regular expression covers all of it.
- `community.general.counter` turns a list into a dictionary of counts. A state that does not occur is not a key - use `default(0)`.
- `summary.json` needs the values of all hosts: one task, `run_once`, `delegate_to: localhost`, `become: false`, with `hostvars`.

## Hint 3

Skeleton - fill in every `"..."` and replace the comments by tasks.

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
        push: "..."                      # the file in the control node, only debian and ubuntu
        datastream: "..."                # the path on the host
        profile: "..."
      # ubuntu, fedora, rocky
    scan: "{{ scan_hosts[inventory_hostname] }}"
    scan_profile: "{{ scan.profile }}"
  tasks:
    # package index (debian, ubuntu), packages, directory (mode!), copy of the data stream
    - name: Scan
      ansible.builtin.command:
        argv: [oscap, xccdf, eval, --profile, "{{ scan_profile }}", "..."]
      register: scan_run
      check_mode: false                  # also scan in a --check run
      changed_when: false
      failed_when: "..."

    # fetch results.xml and report.html

    - name: Count the results per state
      ansible.builtin.set_fact:
        scan_counts: "{{ scan_run.stdout | regex_findall('...', multiline=True) | community.general.counter }}"

    # scan_summary per host (evaluated, verdict), then summary.json once for all hosts
```

Reference: `lab solution 6.04`.
