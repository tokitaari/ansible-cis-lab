# 6.05 - Tailoring: your own profile with documented deviations: Explanation

### What the check verifies
`lab check 6.05` runs `check.sh`; then `lab` runs your `site.yml` once more with `--check` and
expects `changed=0` (`idempotency: true`).

1. **Two misspelled deviations:** the check overrides `deviations` and runs your play on debian, once
   with the rule `use_pam_wheel_group_for_sudo`, once with the value `var_accounts_user_umaks`. The
   other deviations stay as required. Both runs must fail.
2. **Your `site.yml`** on all three hosts must succeed.
3. **The tailoring files:** well-formed, one profile `lab_cis_l1` that extends the right base profile,
   exactly the three deviations with the right values, and a `<remark>` of at least three words in
   each of them.
4. **The results:** scanned with your profile; `use_pam_wheel_group_for_su` is `notselected`,
   `no_nologin_in_shells` is `pass` or `fail`, and the scan used the umask `077`.
5. **The remediation playbook:** it parses, its tags name at least one failed rule and no rule that
   passed, was not applicable or was deselected.

Not checked: whether the reasons are good, and whether somebody ran the remediation.

### How it works

#### A profile that extends a profile
The tailoring file holds only the differences. `extends` names the base profile, `select` switches a
rule on or off, `refine-value` picks another variant of a value. Everything else comes from the data
stream, also after an update: a rule that the next release adds to CIS Level 1 is in your profile
without any work. That is the reason not to copy the whole rule list.

The base profile has different names, `cis_level1_server` on Debian and Ubuntu and `cis_server_l1` on
Fedora. So the template is the same and the file is written per host.

#### The reason travels with the file
XCCDF allows a `<remark>` inside `select` and `refine-value`, but not inside `set-value`. The reference
uses `refine-value` for that reason. The results file then contains the chosen value as
`<set-value ...>077</set-value>`, and that is what the check reads: it proves what the scanner
used, not what the file says.

#### What `oscap` ignores
Three mistakes, measured with OpenSCAP 1.4.3. None of them changes the exit code:

| Mistake | On stderr | Effect |
|---|---|---|
| unknown rule in `select` | `Selector ID(...) does not exist in Benchmark and it will be ignored.` | the deviation is missing |
| unknown value in `refine-value` or `set-value` | nothing | the base value stays |
| unknown `selector` | `Invalid selector '...' ... Using null value instead.` | the rule compares with an empty value |

The reference fails on the first and the third message. The second has none, so a task after the scan
looks for every value of `deviations` in the results: they list each value of the content as
`set-value`, and an unknown name is missing there. It compares the name, not the content, because a
selector such as `15_minutes` is not the value it stands for.

#### From results to a playbook
`generate fix` with a data stream writes fixes for the whole profile: 1858 tasks for CIS Level 1 on
Ubuntu 26.04. With a results file it writes those of the failed rules: 13 tasks in the same test. The
second file can be read by a person. Two things to see in it: `hosts: all`, so without `--limit` it
runs against every host of the inventory, and the value `077` from your tailoring file in its
`vars`. Each task has the name of its rule as a tag.

The play writes this file and stops there. Generated fixes know the rule, not your host: they append
lines to files that a template of your role manages, install packages, and two of them can undo each
other. Take the finding, and fix it in the role.

### Per-family notes

| os_family | Hosts | What differs |
|---|---|---|
| Debian | debian, ubuntu | data stream from the control node, base profile `cis_level1_server`; the umask rules read `/etc/bash.bashrc` and `/etc/profile` |
| RedHat | fedora | data stream from the package, base profile `cis_server_l1`; the umask rules read `/etc/bashrc` and `/etc/profile` |

Measured in containers (plain images for debian and fedora, the lab image for ubuntu): 4, 24 and 7 failed rules on
debian, ubuntu and fedora, one less each than in 6.04 because D1 took the `su` rule out.

### Pitfalls and measured facts

| Symptom | Cause | Fix |
|---|---|---|
| The rule is still in the results although it is deselected | its name is misspelled, `oscap` only warned | fail on `does not exist in Benchmark` in stderr |
| `No profile matching suffix "..." was found` | `--tailoring-file` is missing, the data stream does not know your profile | pass both options |
| `selected="False"` in the file | a YAML boolean printed by Jinja | the filter `lower` |
| The umask in the results is `63` or empty | `077` without quotes is an octal number in YAML | write `"077"` |
| `generate fix` ends with exit code 1, `Could not find Profile` | results of a tailored profile without the tailoring file | add `--tailoring-file` |
| `Unable to open file: '/usr/share/openscap/cpe/openscap-cpe-dict.xml'` from `generate fix` on ubuntu | the Ubuntu package 1.4.3 does not ship that file | harmless, the playbook is written with exit code 0 |
| The remediation has hundreds of tasks | generated from the data stream | `--result-id ""` and the results file |
| A rule stays `notapplicable` although it is selected | selecting does not change the platform condition | scan a VM; tailoring cannot help |

### Real-world notes
- The tailoring file is a policy document. Keep `deviations.yml` in Git, let the security officer
  approve the merge request, and give every record an owner and a review date as in 4.02.
- Use one source for the role and the scanner. If 4.02 excepts a control and the tailoring does not,
  the scan reports an accepted risk as a failure every week, and people stop reading it.
- After an update of the content, compare the rule lists of the base profile before and after. New
  rules arrive without a change in your files.
- Scanning with a tailored profile is not "CIS Level 1 compliant". Say so in the title of the
  profile, as the reference does.

### Further reading
- Lesson [L22 - ComplianceAsCode and tailoring](../../../docs/lessons/L22-complianceascode-and-tailoring.md): rules, controls, profiles, building content, tailoring, remediation - the concepts before this exercise.
- Lesson [L11 - Profiles and exceptions](../../../docs/lessons/L11-profiles-exceptions-and-data-driven-roles.md): exceptions as records.
- Exercise [4.02 - Profiles and exceptions](../../stage4-advanced/4.02-profiles-and-exceptions/README.md): the same decision inside a role.
- [ComplianceAsCode documentation](https://complianceascode.readthedocs.io/en/latest/) - the structure of the project, profiles, building.

## Reference solution

Show it with `lab solution 6.05`, apply it with `lab solve 6.05` (it writes `tailoring/`, `reports/`
and `remediation/` to `/lab/work/6.05/`).
