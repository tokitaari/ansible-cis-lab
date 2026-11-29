# 6.02 - Own plugins: a filter and a callback for the compliance report

*[Deutsch](README.de.md)*

| Stage | Difficulty | Time | CIS reference | Hosts |
|---|---|---|---|---|
| Stage 6 - Beyond the benchmark | ★★★★☆ | ~90 min | - (-) | `targets` |

**Concepts:** `filter plugin`, `callback plugin`, `set_stats`, `plugin options`, `plugin search path`

## Goal

Write two filter plugins that count the findings of an audit and compute a score, and a callback plugin that writes the compliance report at the end of the run - for every host, also for one that failed or could not be reached.

## Background

The report of the 5.01 role counts its findings with a Jinja loop over a `namespace`, and a task
writes it. Nobody can test the loop, and a host that fails before that task is missing from the
report - which then looks better than the fleet is. This exercise moves the counting into a
filter plugin and the report into a callback plugin. Lesson L19 explains both; read it first.

The findings come from the small role `cis_probe` in `/lab/ansible/roles/cis_probe`. It only
reads (`stat`, `slurp`) and sets `cis_probe_findings`: a list of findings like those of 5.01 -
`id`, `level`, `title`, `status`, `reason` - for seven controls. It changes nothing on the
targets, and you do not change it. `lab start 6.02` copies a `site.yml` that applies it and still
counts with the Jinja loop.

The filters and the report follow this contract:

| | What | Rule |
|---|---|---|
| R1 | `cis_counts(findings)` | a dict with all six statuses as keys - `pass`, `fixed`, `fail`, `excepted`, `out-of-profile`, `not-applicable` - and the number of findings with each, 0 included. A finding with any other status: `AnsibleFilterError` whose message names that status |
| R2 | `cis_score(findings)` | (pass + fixed) × 100 / (pass + fixed + fail), rounded down to an integer; `None` when pass + fixed + fail is 0. An unknown status: the same error as R1 |
| R3 | the report | one JSON object with a key per host of the run: `{"status": "ok", "counts": ..., "score": ...}` from the host's `cis_compliance` data, `{"status": "failed"}` for a host with a failed task, `{"status": "unreachable"}` for one that could not be reached, `{"status": "no-data"}` for any other host without data |
| R4 | the summary | after the recap one line per host that starts with the host name; for a host with data it contains the word `score` and the score |

## Requirements

- [ ] `/lab/work/6.02/filter_plugins/` holds a Python file with a class `FilterModule` that provides `cis_counts` (R1) and `cis_score` (R2). They work when called from Python and in a play.
- [ ] `site.yml` uses both filters instead of the Jinja loop and hands the result to the callback: `ansible.builtin.set_stats` per host with the key `cis_compliance` and the keys `counts` and `score` below it.
- [ ] `/lab/work/6.02/callback_plugins/cis_report.py` is an `aggregate` callback named `cis_report` that runs only when it is enabled. Its `DOCUMENTATION` declares the option `report_path`: environment variable `CIS_REPORT_PATH`, default `cis-report.json`.
- [ ] At the end of a run the callback writes the report (R3) to `report_path` and prints the summary (R4) - for every host of the run, also a failed and an unreachable one.
- [ ] `lab check 6.02` passes: it calls your filters with its own cases, runs your `site.yml` with the callback, and runs `cis_probe` with your plugins once more with an unreachable host `ghost` and a failing alpine.

## How to work

```bash
lab start 6.02            # creates /lab/work/6.02/ with site.yml; the role is in /lab/ansible/roles/cis_probe
cd /lab/work/6.02
mkdir -p filter_plugins callback_plugins
ansible-playbook site.yml                                        # the starter: counted in Jinja
# write filter_plugins/<name>.py and callback_plugins/cis_report.py, change site.yml, then:
ANSIBLE_CALLBACKS_ENABLED=cis_report ansible-playbook site.yml   # with your callback
cat cis-report.json
lab check 6.02            # filter cases, your site.yml, a run with a failed and an unreachable host (~1 min)
```

The lab's `ANSIBLE_CONFIG` makes Ansible ignore an `ansible.cfg` in `/lab/work/6.02`: enable the
callback with the environment variable. On fresh targets every probe control fails - a score of
0 on all eight hosts is the right answer there.

Stuck? `lab hint 6.02 1` (gentle) ... `lab hint 6.02 3` (almost the answer).  
Passed? Read `lab explain 6.02` - it covers pitfalls and real-world notes.
The exercise only reads the targets; nothing to reset.

## Bonus (optional)

- Document `cis_counts` with a file `filter_plugins/cis_counts.yml` (keys `DOCUMENTATION`, `EXAMPLES`, `RETURN`) and read it with `ansible-doc -t filter -M filter_plugins cis_counts`.
- Write pytest tests for both filters in `tests/test_filters.py` (pytest is in the control node since 6.01): no findings, every status once, rounding, an unknown status (`pytest.raises`).
- Run `lab solve 2.01` and then your `site.yml` again: which counts change, and on which hosts?
- Use the filters in your 5.01 role: put the filter file into `/lab/work/roles/cis/filter_plugins/`, replace the Jinja loop in `tasks/report.yml` with `cis_findings | cis_counts`, hand the counts over with `set_stats` and enable `cis_report` for a run of 5.01.
- Move both plugins into a collection `lab.cis` (`/lab/work/6.02/collections/ansible_collections/lab/cis/plugins/filter/` and `.../callback/`, plus a `galaxy.yml`). The playbook then calls `lab.cis.cis_counts`, and the callback is enabled as `lab.cis.cis_report` - what does Ansible say when you enable it as `cis_report`?
