# 6.04 - OpenSCAP: scan four hosts and judge the results

*[Deutsch](README.de.md)*

| Stage | Difficulty | Time | CIS reference | Hosts |
|---|---|---|---|---|
| Stage 6 - Beyond the benchmark | ★★★★☆ | ~75 min | - (-) | `debian:ubuntu:fedora:rocky` |

**Concepts:** `OpenSCAP`, `SCAP data stream`, `XCCDF results`, `exit codes`, `applicability`

## Goal

Scan four hosts with OpenSCAP and the CIS Level 1 server profile, bring the results to the control node, and write a summary that does not confuse "nothing failed" with "nothing was checked".

## Background

Your 5.01 role judges its own work. An independent scanner with somebody else's rules is the
cross-check: `oscap` evaluates a *data stream* - here the content of ComplianceAsCode, the project
behind the SCAP Security Guide - and reports one result per rule. Lesson L21 explains the parts,
the result states and the exit codes; read it first.

Where the scanner and the content come from differs per host:

| Host | Scanner package | Data stream | Profile |
|---|---|---|---|
| debian | `openscap-scanner` | `/opt/cac/ds/ssg-debian13-ds.xml` in the control node, copy it to the host | `cis_level1_server` |
| ubuntu | `openscap-scanner` | `/opt/cac/ds/ssg-ubuntu2604-ds.xml` in the control node, copy it to the host | `cis_level1_server` |
| fedora | `openscap-scanner` | package `scap-security-guide`: `/usr/share/xml/scap/ssg/content/ssg-fedora-ds.xml` | `cis_server_l1` |
| rocky | `openscap-scanner` | package `scap-security-guide`: `/usr/share/xml/scap/ssg/content/ssg-rl10-ds.xml` | `cis_server_l1` |

The full profile id is `xccdf_org.ssgproject.content_profile_` plus the name in the table. Rocky is
the odd one out: look closely at what its scan reports.

`summary.json` has one key per host:

| Key | Value |
|---|---|
| `profile` | the full id of the profile |
| `counts` | the number of results per state, e.g. `{"pass": 120, "fail": 9, "notapplicable": 250}`, without `notselected` |
| `evaluated` | the sum of `pass`, `fail`, `error` and `unknown` |
| `verdict` | `no-result` when `evaluated` is 0, `pass` when every evaluated rule passed, `fail` otherwise |

## Requirements

- [ ] `/lab/work/6.04/site.yml` installs what the table names on the four hosts and scans each of them as root. What differs per host is data, not a copy of the tasks.
- [ ] The play takes the profile from the variable `scan_profile`, so that `-e scan_profile=...` overrides it. A scan that could not run fails the play; a scan that found failed rules does not.
- [ ] Every run fetches `/lab/work/6.04/reports/<host>-results.xml` (the XCCDF results) and `/lab/work/6.04/reports/<host>.html` (the report).
- [ ] `/lab/work/6.04/summary.json` follows the table above for all four hosts.
- [ ] A second run reports `changed=0`, and on the hosts only root can read the results: they list the weak spots of the system.
- [ ] `lab check 6.04` passes.

## How to work

```bash
lab start 6.04            # creates /lab/work/6.04/
cd /lab/work/6.04
oscap info --profiles /opt/cac/ds/ssg-debian13-ds.xml   # oscap is in the control node too
vim site.yml
ansible-playbook site.yml --limit debian                # one host first
ansible-playbook site.yml
lab check 6.04            # runs your site.yml, compares summary.json with the results (~2 min)
```

The control node needs `/opt/cac` (`ls /opt/cac/ds`). If it is missing, your image is older than this
exercise: run `./lab.sh up` on the host, it rebuilds the image.

Stuck? `lab hint 6.04 1` (gentle) ... `lab hint 6.04 3` (almost the answer).  
Passed? Read `lab explain 6.04` - it covers pitfalls and real-world notes.
The exercise installs the scanner and changes no setting; `./lab.sh reset <host>` removes it again.

## Bonus (optional)

- Open `reports/debian.html` in a browser and pick one failed rule: which file did the check read, and which fix does the report propose?
- Solve 1.02 and 3.05 (`lab solve`) on fresh targets, scan again and compare the two summaries. Which rules changed, and which of your controls does the profile not see at all?
- Scan alma as well. Find out with `oscap info` which platform its packaged data stream is made for, and compare that with `/etc/os-release`.
- Add the SCAP score (`<score>` in the results) to the summary. Why is it 0 on a host where nothing was evaluated, and what would a dashboard make of that?
