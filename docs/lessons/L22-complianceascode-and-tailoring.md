# L22 - ComplianceAsCode and tailoring: from the rule to your own profile

*[Deutsch](L22-complianceascode-and-tailoring.de.md)*

| Exercises | CIS sections | Reading time | Builds on |
|---|---|---|---|
| 6.05 | - | ~20 min | L11, L21 |

L21 used content as a finished file. This lesson opens it: where the rules are written, how they become
a data stream, and how you fit a profile to your organisation without copying it. At the end stands the
question of what to do with the playbooks that the content can generate.

## Learning goals

After this lesson you can ...

- [ ] find a rule, its test and its place in the benchmark in the ComplianceAsCode sources
- [ ] explain the difference between a control file, a profile and a product
- [ ] build a data stream with a profile of your own
- [ ] write a tailoring file, and choose between tailoring and an own profile
- [ ] prove from the results that a deviation took effect
- [ ] say what a generated playbook is good for and why it does not replace a role

## Theory

### The sources: rule, control file, profile, product

ComplianceAsCode keeps every rule once, for all distributions, and combines them in layers:

| Layer | File | Answers |
|---|---|---|
| rule | `linux_os/guide/.../<rule>/rule.yml` | what is required, why, how severe |
| test and fix | a template named in `rule.yml`, or `oval/`, `ansible/`, `bash/` next to it | how is it tested, how is it fixed |
| value | `<name>.var` | which variants of a number or text exist |
| control file | `controls/cis_<product>.yml` | which rules implement which recommendation, at which level |
| profile | `products/<product>/profiles/<name>.profile` | which selection carries a name |
| product | `products/<product>/product.yml` | which system is this, and what differs on it |

The control node has the sources in `/opt/cac/content`, at the commit in `/opt/cac/REVISION`. Follow one
recommendation through the layers:

```bash
cat /opt/cac/REVISION
cd /opt/cac/content
ls products/debian13/profiles
cat products/debian13/profiles/cis_level1_server.profile
grep -n -A 9 'id: 7.1.5' controls/cis_debian13.yml
less linux_os/guide/system/permissions/files/permissions_important_account_files/file_permissions_etc_shadow/rule.yml
```

The profile has one line of selection: `cis_debian13:all:l1_server`, everything of level `l1_server` in
the control file. The control file lists the rules of a recommendation, here 7.1.5 with three rules about
`/etc/shadow`. Where the benchmark wants a certain value, it stands there too, e.g.
`var_accounts_user_umask=027` in 5.4.3.3. The last file is the third rule of 7.1.5. It has no test of its own: `template: file_permissions` with the path and the mode per product. From this one block the
build makes an OVAL test, a shell fix and an Ansible task.

`{{%` and `{{{` are Jinja with other delimiters, evaluated when the content is *built*. So they do not
collide with the Jinja of the Ansible tasks, which is evaluated when the playbook runs.

### From the sources to a data stream

The build reads everything for one product, resolves Jinja and templates, and links it into one XML file.
The control node has the tools for it: `cmake`, `ninja`, `xsltproc`, `xmllint` and `oscap`. Try it with a
profile of your own, in a copy, because `/opt/cac` is read-only for you:

```bash
mkdir -p /tmp/l22 && cd /tmp/l22
cp -r /opt/cac/content .
cat > content/products/debian13/profiles/lab.profile <<'EOF'
---
documentation_complete: true

title: 'Lab profile'

description: |-
    CIS Level 1 server without the rule about the telnet client.

selections:
    - cis_debian13:all:l1_server
    - '!package_telnet_removed'
EOF
cmake -S content -B build -G Ninja -DSSG_PRODUCT_DEFAULT=OFF -DSSG_PRODUCT_DEBIAN13=ON
ninja -C build debian13-content
oscap info --profiles build/ssg-debian13-ds.xml | grep lab
```

The build took about 30 seconds on two processors. `SSG_PRODUCT_DEFAULT=OFF` matters: without it all
products are built. The new profile selects the same level and removes one rule with `!`.

This is the strong way to a profile of your own. You can also add a rule that no benchmark knows. The price:
you now maintain content. You build it, distribute it, and merge every upstream release.

### Tailoring: a small file next to the content

A *tailoring file* leaves the content untouched. It holds a profile that extends a profile of the data
stream, and only the differences. The command `autotailor` writes one:

```bash
cd /tmp/l22
autotailor -p lab_no_telnet -u package_telnet_removed -v sshd_idle_timeout_value=600 -o tailoring.xml /opt/cac/ds/ssg-debian13-ds.xml cis_level1_server
cat tailoring.xml
oscap xccdf eval --tailoring-file tailoring.xml --profile xccdf_org.ssgproject.content_profile_lab_no_telnet --results results.xml /opt/cac/ds/ssg-debian13-ds.xml > scan.txt 2> scan.err
echo "exit code $?"
grep 'does not exist' scan.err
```

`-u` switches a rule off, `-s` switches one on, `-v` sets a value, `-p` names the new profile. Three elements
carry a deviation:

| Element | Does | Can hold a reason (`remark`) |
|---|---|---|
| `select` | switches a rule on or off | yes |
| `refine-value` | picks one of the variants that the content offers, by `selector` | yes |
| `set-value` | sets any text | no |

`autotailor` writes `select` and `set-value`, without reasons. For an auditor the reason is the most
important part. Like the exceptions in L11, deviations belong into records with a reason, and a template can
turn the records into the file.

What tailoring cannot do: change a test, change a fix, or make a rule applicable. A rule whose platform
condition does not match stays `notapplicable`, selected or not (L21).

### Trust the results, not the file

`oscap` is generous with mistakes in a tailoring file. A rule that does not exist is ignored with a
warning on stderr; a value that does not exist is ignored without one. The exit code does not change. That
is why the example above searches `scan.err`.

The reliable place is the results file. It lists every rule of the content, the deselected ones as
`notselected`, and the values used as `set-value`:

```yaml
- name: Read a profile decision from a results file
  hosts: localhost
  gather_facts: false
  vars:
    telnet_rule: xccdf_org.ssgproject.content_rule_package_telnet_removed
  tasks:
    - name: Read the results of the tailored scan
      ansible.builtin.slurp:
        src: /tmp/l22/results.xml
      register: tailored_results

    - name: Make sure that the deviation took effect
      ansible.builtin.assert:
        that: >-
          tailored_results.content | b64decode
          is regex('<rule-result idref="' ~ telnet_rule ~ '"[^>]*>\s*<result>notselected<')
        quiet: true
```

### Two ways, one decision

| | Tailoring file | Own profile in the content |
|---|---|---|
| You maintain | a few lines of XML | a branch of the sources and a build |
| Content from the distribution's package | stays usable | is replaced by yours |
| After an update | new rules of the base profile arrive by themselves | they arrive after merge and build |
| New rules of your own | not possible | possible |
| Passed on as | two files that belong together | one file |

Start with tailoring. Move to content of your own when you need a rule that does not exist.

### Fixes as a playbook

Most rules come with fixes, and `oscap` writes them as a playbook - for a whole profile or for what
failed in a scan:

```bash
cd /tmp/l22
oscap xccdf generate fix --fix-type ansible --profile cis_level1_server --output profile.yml /opt/cac/ds/ssg-debian13-ds.xml
oscap xccdf generate fix --fix-type ansible --tailoring-file tailoring.xml --result-id "" --output failed.yml results.xml
grep -c -- '- name:' profile.yml failed.yml
grep -n 'hosts:' failed.yml
```

The first file has well over a thousand tasks, the second a few. Nothing runs here: `generate fix` only
writes files. `hosts: all` in them is a trap. Started in the lab without `--limit`, such a playbook changes
every target.

Use them as a source, not as a tool:

- **Good for:** seeing how others fix a rule, a quick fix on a throw-away machine, the list of tags (each task
  carries its rule as a tag).
- **Not good for:** hosts that a role manages. The tasks add single lines to files that your template writes
  whole. At the next run of the role they are gone, or both tools change the file in turn.

The way that lasts: the scan finds, a person decides, the role fixes, the next scan confirms.

When you are done, remove the copy and the build, about 300 MB:

```bash
rm -rf /tmp/l22
```

## CIS background

The CIS expects that a benchmark is adapted. Its recommendations describe a starting point, and its texts
name the impact so that you can decide. What an audit asks for is not "no deviation" but "a decided
deviation": who, why, until when. A tailoring file with remarks is the technical half of that answer. Owner
and review date belong into your records, as in 4.02.

After a deviation the result is no longer "CIS Level 1". Give the profile a title that says so.

## Platform differences

| os_family | Base profile of CIS Level 1 server | Where the content in the lab comes from |
|---|---|---|
| Debian | `cis_level1_server` | built in the control node from a pinned commit |
| RedHat | `cis_server_l1` | package `scap-security-guide` |
| Suse | none at the pinned commit (SLES has e.g. `pci-dss-4`) | not used in the lab |
| Alpine | none | - |
| Archlinux | none | - |

One tailoring file therefore does not fit all hosts: the name behind `extends` differs. Rule names are
shared, but a product contains only the rules that somebody enabled for it. Check each deviation on each
product.

### In the lab containers

Building, tailoring and generating playbooks need no target and work in the control node without limits. In
the containers only rules without a kernel condition show an effect. A deviation on an SSH rule is correct,
but the result stays `notapplicable`.

## Pitfalls

| Symptom | Cause | Fix |
|---|---|---|
| A deselected rule still fails | its name is misspelled, only stderr says so | search stderr for `does not exist in Benchmark` |
| A changed value has no effect | the value name is misspelled, no message at all | read `set-value` in the results |
| The own profile is not found | the scan has no `--tailoring-file` | pass both options, also to `generate fix` |
| A build takes many minutes | all products are built | `-DSSG_PRODUCT_DEFAULT=OFF` and one product |
| `Permission denied` when editing the sources | `/opt/cac` belongs to root | work in a copy |
| The profile lost rules after an update | the base profile changed | compare the rule lists before and after |
| A generated playbook changes all targets | `hosts: all` and no `--limit` | do not run it unreviewed; always `--limit` and `--check --diff` first |

## Exercises

| Exercise | What this lesson prepares |
|---|---|
| [6.05](../../exercises/stage6-beyond-the-benchmark/6.05-tailored-profile/README.md) | tailoring files with reasons, silently ignored deviations, proof from the results, fixes for failed rules only |

Start an exercise with `lab start <id>`; `lab show <id>` prints its README.

## Self-check

1. Your organisation drops 6 of 400 rules and sets two values. Tailoring or an own profile?

   <details><summary>Answer</summary>

   Tailoring. It needs eight small elements, the packaged content stays in use, and new rules of the base
   profile arrive with every update. An own profile pays off when you need rules that do not exist.

   </details>

2. The rule list of the profile is in the control file, not in the `.profile` file. What is the advantage?

   <details><summary>Answer</summary>

   The control file maps each recommendation of the benchmark to rules and levels once. Level 1 and
   Level 2, server and workstation, are then four profiles with one line each, and nobody has to keep four
   long lists in step.

   </details>

3. A scan with a tailoring file ends with exit code 2, as expected. Does that prove that the deviations took
   effect?

   <details><summary>Answer</summary>

   No. Ignored deviations do not change the exit code, and 2 only says that some rule did not pass. Look into the
   results: a dropped rule is `notselected`, a changed value is in `set-value`.

   </details>

4. An SSH rule is `notapplicable` in the container. A colleague wants to add it with `select`. Does that help?

   <details><summary>Answer</summary>

   No. Selection decides whether the profile contains the rule, the platform condition decides whether it is
   evaluated. The rule needs a system with a kernel package: scan a VM.

   </details>

5. Why does your role's next run undo a fix from a generated playbook, and what follows from that?

   <details><summary>Answer</summary>

   The role writes the whole file from a template, and the added line is not in it. Two tools that manage the
   same file never agree. So the fix belongs into the role; the generated task shows at most how.

   </details>

## Further reading

- Exercise [6.05](../../exercises/stage6-beyond-the-benchmark/6.05-tailored-profile/README.md) - a tailored profile with documented deviations.
- [L21 - Scanning with OpenSCAP](L21-scanning-with-openscap.md) - data streams, result states, applicability.
- [L11 - Profiles, exceptions and data-driven roles](L11-profiles-exceptions-and-data-driven-roles.md) - the same decision inside a role.
- [ComplianceAsCode: building the content](https://complianceascode.readthedocs.io/en/latest/manual/developer/02_building_complianceascode.html) - requirements and build options.
- [ComplianceAsCode: creating content](https://complianceascode.readthedocs.io/en/latest/manual/developer/03_creating_content.html) - rules, templates, controls and profiles in detail.
- [ComplianceAsCode on GitHub](https://github.com/ComplianceAsCode/content) - the sources and the releases.
- [Glossary](../GLOSSARY.md) - terms of this lesson: ComplianceAsCode, control file, tailoring
