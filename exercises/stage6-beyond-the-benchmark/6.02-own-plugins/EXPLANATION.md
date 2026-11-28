# 6.02 - Own plugins: a filter and a callback for the compliance report: Explanation

### What the check verifies
`lab check 6.02` runs `check.sh`; it reads the targets only. Then `lab` runs your `site.yml`
once more with `--check` and expects `changed=0` (`idempotency: true`).

1. **Files:** `site.yml` uses `cis_counts` and `cis_score`, `filter_plugins/` exists,
   `callback_plugins/cis_report.py` exists.
2. **The filters from Python:** every `.py` file of `filter_plugins/` is imported, and the
   `FilterModule` classes must provide both filters. Six cases with the expected counts and
   scores: no findings (score `None`), every status once (66), 1 pass and 2 fail (33), 2 pass and
   1 fail (66 - `round()` would give 67), only statuses that are not assessed (`None`), 1 fixed
   and 3 fail (25). The score must be an `int` (or `None`), not a float. A finding with the
   status `passed` must raise `AnsibleFilterError` in both filters, with `passed` in the message.
3. **The filters in a play:** a playbook builds the findings with `community.general.dict_kv`
   and asserts counts and score - the filter gets Ansible's lazy containers there.
4. **The documentation:** `ansible-doc -j -t callback -M callback_plugins cis_report` must read
   it: type `aggregate` (or `notification`), option `report_path` with the environment variable
   `CIS_REPORT_PATH` and the default `cis-report.json`.
5. **Your `site.yml`** with `ANSIBLE_CALLBACKS_ENABLED=cis_report`: exit code 0, no `Callback
   dispatch ... failed` warning, a report entry `ok` for each of the eight targets whose counts
   add up to 7 (the probe's controls), and a summary line with `score` for each of them after the
   recap.
6. **A run with a failed and an unreachable host:** the check's own playbook applies `cis_probe`
   (Level 2, another exception), hands counts and score over with your filters and `set_stats`,
   and keeps every host's findings for itself. A second inventory adds `ghost` (127.0.0.1, port 1)
   and gives alpine an invalid level, so the role's first task fails there. The report must then
   be exactly: `unreachable` for ghost, `failed` for alpine, and for the other seven the counts
   and the score that the check computes from the same findings.
7. **Enabling and the default path:** on debian alone, once without `ANSIBLE_CALLBACKS_ENABLED`
   (no file may appear) and once with it but without `CIS_REPORT_PATH` (`cis-report.json` must
   appear in the current directory).

Not checked: whether the report keeps `level` and `title` (it does not need them), the summary
lines of failed and unreachable hosts, the `ini` setting of the option, `aggregate` in your
`set_stats` task. Measured with the reference on all eight targets: the check 42 s,
`tools/run-solutions.sh 6.02` 136 s (with reset, 0.02 and the second run).

### How it works

#### One function, two callers
A filter is a plain function, so the check calls it twice. From Python it gets real `list`s and
`dict`s, and a wrong case shows as `cis_score(2 pass, 1 fail) = 67, expected 66`. From a play it
gets `_AnsibleLazyTemplateList` and `_AnsibleLazyTemplateDict` (ansible-core 2.19 and later): they
derive from `list` and `dict`, so `isinstance()`, `for`, `.get()` and `len()` work, `type(x) is
list` does not. Measured: a mutant that checked `type(findings) is not list` passed every Python
case and failed step 3. An exception in a filter reaches the user as `The filter plugin
'cis_counts' failed: <message>` whatever its class; the check insists on `AnsibleFilterError`
because that is what Ansible's own filters raise and what a caller can catch.

#### What the callback sees at the end
`v2_playbook_on_stats(stats)` runs once, after the recap. `stats.processed` names every host the
run touched - ghost included, although no module ever ran there. `stats.dark` holds the
unreachable hosts, `stats.failures` those with a failed task. `stats.custom` holds what
`set_stats` handed over, under the host's name with `per_host: true`. alpine fails at the
role's first task (`assert` on the level), so it never reaches `set_stats` and has no entry;
ghost does not either. A callback that walks `stats.custom` instead of `stats.processed` leaves
both out - measured with a mutant: `ghost: missing in the report`, `alpine: missing in the report`.
And one that looks only at `stats.custom` but walks `stats.processed` reports both as `no-data`,
which hides why. The values in `stats.custom` are Ansible's tagged types (`_AnsibleTaggedDict`,
`_AnsibleTaggedInt`); `json.dump` writes them like their plain types, `None` as `null`.

#### Enabling, options, and errors that do not fail
`CALLBACK_NEEDS_ENABLED = True` keeps the callback quiet until `ANSIBLE_CALLBACKS_ENABLED` names
it. The check's step 7 runs once with the variable *unset*: measured with ansible-core 2.21, an
empty `ANSIBLE_CALLBACKS_ENABLED=` silences even a callback with `NEEDS_ENABLED = False`, so only
an unset variable shows the difference. An `ansible.cfg` in `/lab/work/6.02` does not help: the
control node sets `ANSIBLE_CONFIG`, and Ansible reads that one file only.
The option exists only through `DOCUMENTATION`: `get_option("report_path")` takes the
environment variable, then an `ini` entry, then the default. Without the string `get_option()`
raises `KeyError('report_path')`. Any exception in a callback becomes `[WARNING]: Callback
dispatch 'v2_playbook_on_stats' failed for plugin 'cis_report': ...`, and the run still ends with
0 - so step 5 searches the output for that line, and steps 6 and 7 look for the file itself. The
reference also creates the directory of `report_path` if it is missing: `lab solve 6.02` writes to
`/lab/work/6.02/` before `lab start 6.02` has created it.

#### A score that counts only what was assessed
`excepted`, `out-of-profile` and `not-applicable` are not results of a check on the host, so the
score leaves them out: (pass + fixed) of (pass + fixed + fail). With nothing assessed there is no
score - `None`, not 0 and not 100, both of which would claim a result. Rounding down keeps a host
with one failing control below 100 whatever the number of controls.

### Per-family notes

Fresh targets after 0.02, as `cis_probe` sees them (measured):

| os_family | Hosts | What the probe meets |
|---|---|---|
| Debian | debian, ubuntu | `passwd`/`group` 0664, `shadow` and `gshadow` root:shadow 0644, banners with `\` escapes, no `auditctl` |
| RedHat | rocky, alma, fedora | as Debian, but `shadow` and `gshadow` root:root 0644; fedora's banners are symbolic links (`slurp` follows them) |
| Suse | opensuse | no `/etc/gshadow` (`not-applicable`), `shadow` root:shadow 0644 |
| Alpine | alpine | no `/etc/gshadow`, `shadow` root:shadow 0644 |
| Archlinux | arch | `auditctl` installed - the only host where `6.3-auditctl` passes at Level 2 (Level 1: out of profile) |

Level 1 with the starter's exception: score 0 everywhere, 5 fail (4 and one `not-applicable` on
opensuse and alpine), 1 excepted, 1 out of profile. The check's Level 2 run without that
exception gives arch 16 (1 of 6), the others 0.

### Pitfalls and measured facts

| Symptom | Cause | Fix |
|---|---|---|
| `cis_score(2 pass, 1 fail) = 67, expected 66` | `round()` | `(pass + fixed) * 100 // assessed` |
| `cis_score(...) = 66.66666666666667` | `/` gives a float | `//` |
| `cis_counts(no findings) = {}` | only statuses that occur are counted | start from all six keys with 0 |
| `cis_score(no findings) = 0, expected None` | 0 claims a result | `None` when nothing was assessed |
| The Python cases pass, the play fails | `type(x) is list` on a lazy container | `isinstance()` |
| `raises ValueError ... not AnsibleFilterError` | another exception class | `from ansible.errors import AnsibleFilterError` |
| ghost and alpine `missing in the report` | the callback walks `stats.custom` | walk `stats.processed` |
| ghost and alpine `no-data` | `stats.dark` and `stats.failures` not looked at | check them first |
| `the callback wrote cis-report.json without being enabled` | `CALLBACK_NEEDS_ENABLED = False` (or missing) | `True` |
| `[WARNING]: Callback dispatch ... failed`, exit code 0 | an exception in the callback | read the message; the run does not fail for you |
| `ansible-doc ... Missing documentation` | no `DOCUMENTATION` string | add it; `get_option()` needs it too |
| site.yml: every host `no-data` | no `set_stats`, `per_host: false`, or another key | `per_host: true`, key `cis_compliance` |
| `Skipping callback plugin 'cis_report', unable to load` | the callback lives in a collection | enable it by its FQCN, e.g. `lab.cis.cis_report` |

### Real-world notes
- Plugins that more than one project uses belong in a collection, with `ansible-test sanity` and
  unit tests in CI. A filter is the easiest plugin to test: no host, no connection.
- For CI, ansible-core ships a callback that writes JUnit XML (`ansible.builtin.junit`); for
  timing, `ansible.posix.profile_tasks`. Read them before you write your own.
- A report that a pipeline uploads needs a guard: remove the old file before the run, check that
  a new one exists afterwards, and treat the `Callback dispatch` warning as an error.
- On AWX or Ansible Automation Platform the playbook runs in an execution environment: a callback
  must be in the image or next to the playbook, and the platform's own callback stays the
  `stdout` one.
- A score is a summary for people, not the audit: keep the findings next to it, with the controls
  that were excepted and why.

### Further reading
- Lesson [L19 - Own plugins](../../../docs/lessons/L19-own-plugins.md): plugin types and paths, filters, lazy containers, callbacks, options, `set_stats` - the concepts before this exercise.
- Lesson [L10 - Compliance reporting](../../../docs/lessons/L10-compliance-reporting.md): findings as data, the statuses, the report of 5.01.
- Exercise [5.01 - Capstone: CIS role with audit and enforce mode](../../stage5-capstone/5.01-capstone-cis-role/README.md): the Jinja loop this exercise replaces.
- [Ansible: developing plugins](https://docs.ansible.com/projects/ansible/latest/dev_guide/developing_plugins.html) - filter and callback plugins, `DOCUMENTATION`, `get_option()`.
- [`ansible.builtin.set_stats`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/set_stats_module.html) - `per_host`, `aggregate`.

## Reference solution

Show it with `lab solution 6.02`, apply it with `lab solve 6.02` (it runs `site.yml` with the
callback enabled, writes `/lab/work/6.02/cis-report.json` and changes nothing on the targets).
