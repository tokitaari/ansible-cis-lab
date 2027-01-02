# 6.05 - Tailoring: your own profile with documented deviations

*[Deutsch](README.de.md)*

| Stage | Difficulty | Time | CIS reference | Hosts |
|---|---|---|---|---|
| Stage 6 - Beyond the benchmark | ★★★★☆ | ~75 min | - (-) | `debian:ubuntu:fedora` |

**Concepts:** `ComplianceAsCode`, `XCCDF tailoring`, `documented deviations`, `refine-value`, `generated remediation`

## Goal

Turn the CIS Level 1 profile into the profile of your organisation: one rule less, one rule more, one value stricter, each with its reason inside the file the scanner reads. Then let OpenSCAP write a playbook for what failed, and review it instead of running it.

## Background

No organisation follows a benchmark to the letter. In 4.02 you kept exceptions as records with a
reason; a scanner needs the same information in its own format. A *tailoring file* is a small XML
file next to the data stream: a new profile that extends an existing one. The content stays as it
was delivered. Lesson L22 explains tailoring, where the rules come from, and generated playbooks;
read it first.

These are the three deviations:

| | Name | In the base profile | In yours |
|---|---|---|---|
| D1 | rule `use_pam_wheel_group_for_su` | selected | not selected: administrators use `sudo` |
| D2 | rule `no_nologin_in_shells` | not selected | selected: `/etc/shells` must not list `nologin` |
| D3 | value `var_accounts_user_umask` | `027` | `077`: shared administration hosts |

In the files a rule is `xccdf_org.ssgproject.content_rule_<name>`, a value
`xccdf_org.ssgproject.content_value_<name>`. Rocky is not part of this exercise: a tailoring file
selects rules, it cannot make them applicable.

## Requirements

- [ ] `/lab/work/6.05/deviations.yml` holds the deviations in the variable `deviations`: a list of records, for a rule with `rule`, `selected` and `reason`, for a value with `value`, `selector` and `reason`.
- [ ] `/lab/work/6.05/site.yml` builds `/lab/work/6.05/tailoring/<host>.xml` from that variable: one profile with the id `xccdf_org.ssgproject.content_profile_lab_cis_l1` that extends the CIS Level 1 server profile of the host (names as in 6.04). Every deviation carries its reason as a `<remark>`, and there is no other deviation.
- [ ] The play scans debian, ubuntu and fedora with this profile and fetches `reports/<host>-results.xml` and `reports/<host>.html`, as in 6.04.
- [ ] A deviation that `oscap` ignores fails the play: a misspelled rule, and also a misspelled value.
- [ ] `/lab/work/6.05/remediation/<host>.yml` is a playbook that OpenSCAP generated from the results, with fixes for the failed rules only. Your play does not run it.
- [ ] `lab check 6.05` passes, and a second run reports `changed=0`.

## How to work

```bash
lab start 6.05            # creates /lab/work/6.05/
cd /lab/work/6.05
cp ../6.04/site.yml .     # your scan from 6.04 is the starting point: remove rocky and the summary
mkdir -p templates
vim deviations.yml templates/tailoring.xml.j2 site.yml
ansible-playbook site.yml --limit debian
ansible-playbook site.yml
less remediation/debian.yml
lab check 6.05            # a misspelled rule and value, your site.yml, tailoring, results, remediation (~2 min)
```

Stuck? `lab hint 6.05 1` (gentle) ... `lab hint 6.05 3` (almost the answer).  
Passed? Read `lab explain 6.05` - it covers pitfalls and real-world notes.
The exercise changes no setting on the hosts; nothing to reset.

## Bonus (optional)

- Read `remediation/debian.yml` and run only the umask fix on debian: `ansible-playbook remediation/debian.yml --limit debian -b --tags accounts_umask_etc_profile --check --diff` first, then without `--check`. Scan again: did the rule change to `pass`?
- Why is `--limit` not optional in that command? Look at the `hosts:` line of the generated playbook.
- Write the same profile with `autotailor` and compare the two files. What is missing in the generated one?
- Build the profile into the content itself, as L22 shows, and scan with your own data stream without a tailoring file. Which of the two ways would you hand to another team?
