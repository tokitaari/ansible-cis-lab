# L21 - Scanning with OpenSCAP: data streams, results and what was not checked

*[Deutsch](L21-scanning-with-openscap.de.md)*

| Exercises | CIS sections | Reading time | Builds on |
|---|---|---|---|
| 6.04 | - | ~20 min | L10, L14, L17 |

A role that reports on itself checks what its author thought of. A scanner brings somebody else's
rules and evaluates them on the same host. This lesson shows what OpenSCAP reads, what it reports,
and why the most dangerous result of a scan is an empty one that looks green.

## Learning goals

After this lesson you can ...

- [ ] name the parts of a SCAP data stream and say what each of them is for
- [ ] find the profiles of a data stream and run a scan with one of them
- [ ] explain the three exit codes of `oscap xccdf eval` and the result states of a rule
- [ ] explain on three levels why a rule is `notapplicable`
- [ ] tell a clean host from a host that was not checked
- [ ] choose between XCCDF results, ARF and the HTML report

## Theory

### What a scanner needs: engine and content

OpenSCAP is the engine: the library and the command `oscap`. It knows nothing about CIS. The rules
come as *content*, written in the formats of SCAP, the Security Content Automation Protocol of NIST:

| Part | Holds | Comparable to |
|---|---|---|
| XCCDF | the checklist: rules with text, severity and fixes, values, and profiles that select them | the benchmark PDF |
| OVAL | the technical tests: which file, which package, which value | the audit command of a recommendation |
| CPE | names for platforms, and the tests that recognise them | a `when` condition on facts |
| OCIL | questions for a person, where no test is possible | a *Manual* recommendation |

A *data stream* packs all of them into one XML file, named `ssg-<product>-ds.xml` in the content used
here. SSG stands for SCAP Security Guide, the name of the packages; the project behind it is
ComplianceAsCode (L22). The control node has two data streams in `/opt/cac/ds`. Look into one:

```bash
oscap info --profiles /opt/cac/ds/ssg-debian13-ds.xml
oscap info --profile cis_level1_server /opt/cac/ds/ssg-debian13-ds.xml
```

The first command lists the profiles: id, colon, title. Besides CIS there are others, such as the
ones of the French agency ANSSI. The second shows one profile. `oscap` accepts the short name as long
as it is unambiguous; the full id is `xccdf_org.ssgproject.content_profile_cis_level1_server`.

### A scan and its three exit codes

The control node is a Debian 13 itself, so you can scan it without a target. The scan only reads:

```bash
mkdir -p /tmp/l21 && cd /tmp/l21
oscap xccdf eval --profile anssi_bp28_minimal --results results.xml --report report.html /opt/cac/ds/ssg-debian13-ds.xml > scan.txt 2> scan.err
echo "exit code $?"
tr -d '\r' < scan.txt | grep '^Result' | sort | uniq -c
```

`oscap` prints a title, a rule and a result for every selected rule. The exit code sums it up:

| Exit code | Meaning |
|---|---|
| 0 | the scan ran, and no rule ended with `fail`, `error` or `unknown` |
| 2 | the scan ran, and at least one rule ended with `fail`, `error` or `unknown` |
| 1 | the scan did not run: unknown profile, unreadable file |

So 2 is not yet a finding: whether a rule failed or its test broke is only in the results. The code
here is 2. This scan runs as your user, not as root. Some tests cannot read what they need then, so
a real scan runs with `become`. For one question, one rule is enough:

```bash
oscap xccdf eval --profile cis_level1_server --rule xccdf_org.ssgproject.content_rule_file_permissions_etc_shadow /opt/cac/ds/ssg-debian13-ds.xml
```

In a playbook 2 must not stop the play, and 1 must. The same rule from Ansible:

```yaml
- name: Scan one rule and keep the two kinds of failure apart
  hosts: localhost
  gather_facts: false
  tasks:
    - name: Evaluate the permissions of /etc/shadow
      ansible.builtin.command:
        argv:
          - oscap
          - xccdf
          - eval
          - --profile
          - cis_level1_server
          - --rule
          - xccdf_org.ssgproject.content_rule_file_permissions_etc_shadow
          - /opt/cac/ds/ssg-debian13-ds.xml
      register: shadow_scan
      changed_when: false
      failed_when: shadow_scan.rc == 1   # 2 = look at the results, the scan itself ran

    - name: Show the result
      ansible.builtin.debug:
        msg: "{{ shadow_scan.stdout | regex_findall('^Result\\s+(\\w+)', multiline=True) | first }}"
```

The module `command` calls every exit code but 0 a failure; `failed_when` replaces that judgement.
`changed_when: false` says that the task only looked.

### One result per rule

| State | Meaning | Does it say something about the host? |
|---|---|---|
| `pass` | the test found what the rule wants | yes |
| `fail` | the test found something else | yes |
| `error` | the test itself broke | no, look at the message |
| `unknown` | the test could not decide | no |
| `notapplicable` | the rule is not meant for this platform | no |
| `notchecked` | there is no automated test | no, a person must look |
| `notselected` | the profile does not contain the rule | no |
| `informational` | reported, but not counted | no |
| `fixed` | failed, and repaired during this scan | yes |

Only the lines with a *yes* are statements about the host. A score is a further step away: the SCAP
score weighs the rules that passed against those that were evaluated, and it does not say how many
those were.

### Why a rule is `notapplicable`

`oscap` decides in three steps whether it runs a test:

1. **The benchmark.** The data stream names the operating systems it was written for, as CPE names. If
   none of them matches the host, *every* rule is `notapplicable`.
2. **The group.** A group of rules can have a condition of its own, e.g. that a package is installed.
3. **The rule.** The same for a single rule.

You can see step 1 by scanning the control node with the content for Ubuntu:

```bash
oscap xccdf eval --profile cis_level1_server /opt/cac/ds/ssg-ubuntu2604-ds.xml > other.txt 2> other.err
echo "exit code $?"
tr -d '\r' < other.txt | grep '^Result' | sort | uniq -c
```

Exit code 0, and 442 times `notapplicable` (measured with the content in the control node). Nothing
failed, because nothing was checked. A job that only looks at the exit code reports this host as clean.

Steps 2 and 3 explain the long list of `notapplicable` in containers. The content has the
conditions `machine`, which looks for `/.dockerenv` and `/run/.containerenv`, and
`system_with_kernel`, which looks for an installed kernel package. In the CIS Level 1 server profile
for Debian 13, 228 of 427 rules depend on the kernel package and 7 on `machine`. All SSH rules of the
profile are among the 228: a container image usually has no kernel package, and the authors assume
that it does not run its own SSH server either.

So ask two questions about every scan: how many rules failed, and how many were evaluated.

### Results, ARF and the report

| Option | Writes | For |
|---|---|---|
| `--results <file>` | the checklist plus a `TestResult` with one `rule-result` per rule | scripts, later fixes (L22) |
| `--results-arf <file>` | the same inside ARF, a wrapper with data stream, results and host data | systems that collect scans |
| `--report <file>` | an HTML page with findings, descriptions and fixes | people |

All three can be written by one scan. They are large, several megabytes per host, because the whole
checklist is in them. And they are sensitive: a list of everything that is open on a host. On the
target they belong into a directory that only root can read.

The option `--remediate` runs the fixes of failed rules right after the scan. It changes the system
without a dry run, without a diff and without your role knowing about it. This lab does not use it;
L22 shows the other way.

## CIS background

The CIS has a scanner of its own, CIS-CAT, with its own content. The CIS profiles of ComplianceAsCode
are written by another project, from the same PDFs. Differences are normal: an interpretation, a
benchmark version, a rule that is not automated yet. Some profiles call themselves a *draft* in their
title; the ones for Fedora and Ubuntu 26.04 do so at the time of writing.

*Automated* and *Manual* (L01) return here. A manual recommendation has no test, so it is
`notchecked` or missing. A scan never covers the whole benchmark, and a report should say so.

## Platform differences

| os_family | Scanner package | Content for the lab's release |
|---|---|---|
| Debian | `openscap-scanner` | from the control node: `ssg-debian13-ds.xml`, `ssg-ubuntu2604-ds.xml` |
| RedHat | `openscap-scanner` | package `scap-security-guide`; `ssg-fedora-ds.xml` on fedora, `ssg-rl10-ds.xml` on rocky |
| Suse | not used in the lab | the project has content for openSUSE and SLES |
| Alpine | `openscap` | none |
| Archlinux | `openscap` | none |

Debian and Ubuntu package the content as `ssg-debian` and `ssg-debderived`. A package from before the
release of your distribution has no data stream for it - check with `oscap info`, never by the name
of the package.

### In the lab containers

The scan works in the containers, but it sees less than on a VM: file permissions, accounts and
packages are evaluated, SSH, sysctl, audit and partitions are not. On the rocky target the packaged
content evaluates no rule at all; exercise 6.04 uses that host for exactly this reason. See also
[container limits](../CONTAINER_LIMITS.md).

## Pitfalls

| Symptom | Cause | Fix |
|---|---|---|
| A green scan on a badly configured host | every rule is `notapplicable`, exit code 0 | count the evaluated rules; compare `oscap info` with `/etc/os-release` |
| `No profile matching suffix ... was found` | the profile has another name in this data stream | `oscap info --profiles <file>` |
| `grep '^Result.*pass'` works, splitting at the tab does not | `oscap` writes a carriage return after the word `Result` | remove it with `tr -d '\r'`, or read the XML |
| The Ansible task fails although the scan ran | exit code 2 means `fail`, `error` or `unknown` somewhere | `failed_when` on exit code 1 |
| Many results are `unknown` or `error` | the scan ran without root | `become: true` |
| A warning about a remote component | the data stream links to a vulnerability feed | ignore it for a configuration scan |
| Another number of rules than last month | the content was updated | record the content version with the results |

## Exercises

| Exercise | What this lesson prepares |
|---|---|
| [6.04](../../exercises/stage6-beyond-the-benchmark/6.04-openscap-scan/README.md) | profiles and data streams, the three exit codes, result states, the empty green scan, fetching results and report |

Start an exercise with `lab start <id>`; `lab show <id>` prints its README.

## Self-check

1. A nightly scan of 300 hosts reports "0 failed rules" for 20 of them. What do you ask first?

   <details><summary>Answer</summary>

   How many rules were evaluated on these 20 hosts. With content for another operating system every
   rule is `notapplicable`, none fails, and the exit code is 0. A host is clean only if rules were
   evaluated and none of them failed.

   </details>

2. Your playbook runs `oscap xccdf eval` with `failed_when: false`, "because it fails on every
   finding". What goes wrong later?

   <details><summary>Answer</summary>

   Exit code 1 is swallowed too. After a typing error in the profile, or when the data stream is gone,
   no scan runs, and the play fetches the results of the last successful one. Accept 0 and 2 and let
   1 fail.

   </details>

3. In the container 228 rules are `notapplicable` because there is no kernel package. May you report
   them as passed, since the host has its own kernel settings anyway?

   <details><summary>Answer</summary>

   No. `notapplicable` says nothing about the host. The SSH rules are among them, and the targets do
   run an SSH server. Report them as not evaluated with the reason, and check them in another way:
   with your role's audit mode, or with a scan of a VM.

   </details>

4. Why does the same host get more findings from OpenSCAP than from your 5.01 role?

   <details><summary>Answer</summary>

   The profile has more rules than your role has controls, and it reads some of them differently. That
   is the point of a second opinion. Go through the differences one by one: a gap in the role, an
   exception you already decided on, or an interpretation you do not share.

   </details>

5. A colleague sends you the HTML report and asks for a script that counts findings. What do you ask
   for instead?

   <details><summary>Answer</summary>

   The file from `--results`. The report is made for people, and its layout can change with every
   release. The XCCDF results have one `rule-result` element with one `result` per rule.

   </details>

## Further reading

- Exercise [6.04](../../exercises/stage6-beyond-the-benchmark/6.04-openscap-scan/README.md) - scan four hosts and judge the results.
- [L10 - Compliance reporting](L10-compliance-reporting.md) - findings as data, and the states of the lab's own report.
- [L17 - What the containers cannot show](L17-what-containers-cannot-show.md) - the areas that need a real machine.
- [OpenSCAP user manual](https://github.com/OpenSCAP/openscap/blob/main/docs/manual/manual.adoc) - all options of `oscap`.
- [NIST: Security Content Automation Protocol](https://csrc.nist.gov/projects/security-content-automation-protocol) - the standards behind XCCDF, OVAL and CPE.
- [ComplianceAsCode: the platform `system_with_kernel`](https://github.com/ComplianceAsCode/content/blob/master/shared/applicability/system_with_kernel.yml) - the condition behind most `notapplicable` results in a container.
- [Glossary](../GLOSSARY.md) - terms of this lesson: applicability, ARF, CPE, data stream, OpenSCAP, OVAL, SCAP, XCCDF
