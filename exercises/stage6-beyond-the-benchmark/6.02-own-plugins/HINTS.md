# 6.02 - Own plugins: a filter and a callback for the compliance report

## Hint 1

Look at the data first: run the starter `site.yml` and read `cat /lab/ansible/roles/cis_probe/tasks/main.yml` - every finding is a dict with a `status`. Then build one piece at a time. A filter file needs a class `FilterModule` with a method `filters()` that returns `{"cis_counts": <function>, ...}`; test the function from Python before you use it in `site.yml`. A callback is a class `CallbackModule` derived from `CallbackBase`; its method `v2_playbook_on_stats(self, stats)` runs once after the recap. Lesson L19 shows both with other examples, and how to enable a callback.

## Hint 2

- `cis_counts`: start from `dict.fromkeys(<the six statuses>, 0)` and add 1 per finding; a status that is not a key is the error case. Raise `AnsibleFilterError` (`from ansible.errors import AnsibleFilterError`) and put the status into the message.
- `cis_score`: build on `cis_counts`, so the unknown status raises there too. "Rounded down" is `//` on integers; Python's `round()` gives 67 for 66.7, the contract wants 66.
- Test with `isinstance()`, never with `type(x) is list`: a play hands lazy containers to the filter.
- `set_stats`: `data: {cis_compliance: {counts: ..., score: ...}}`, `per_host: true`. The default `aggregate: true` would add the numbers of two calls; one probe per host and run is meant to replace.
- In the callback: `stats.processed` (every host of the run), `stats.failures`, `stats.dark` (unreachable), `stats.custom[<host>]` (the `set_stats` data). A host that failed before `set_stats` has no `stats.custom` entry.
- The option needs a `DOCUMENTATION` string; `self.get_option("report_path")` reads it. Check with `ansible-doc -t callback -M callback_plugins cis_report`.
- An exception in the callback only gives `[WARNING]: Callback dispatch ... failed` and exit code 0: look for that line after each run.

## Hint 3

Skeletons - fill in every `"..."`. In `site.yml`, replace the debug task of the starter with a `set_stats` task that uses both filters.

```python
# filter_plugins/cis_filters.py
from ansible.errors import AnsibleFilterError

STATUSES = ("...",)                  # the six statuses of R1


def cis_counts(findings):
    counts = dict.fromkeys(STATUSES, 0)
    for finding in findings:
        ...                          # unknown status -> AnsibleFilterError naming it
    return counts


def cis_score(findings):
    counts = cis_counts(findings)
    assessed = "..."                 # pass + fixed + fail
    ...                              # None when nothing was assessed, else rounded down


class FilterModule:
    def filters(self):
        return {"...": cis_counts, "...": cis_score}
```

```python
# callback_plugins/cis_report.py
import json

from ansible.plugins.callback import CallbackBase

DOCUMENTATION = r"""
name: cis_report
type: aggregate
short_description: "..."
description: "..."
options:
  report_path:
    description: "..."
    default: "..."
    env:
      - name: "..."
"""


class CallbackModule(CallbackBase):
    CALLBACK_VERSION = 2.0
    CALLBACK_TYPE = "..."
    CALLBACK_NAME = "..."
    CALLBACK_NEEDS_ENABLED = "..."

    def v2_playbook_on_stats(self, stats):
        report = {}
        for host in sorted(stats.processed):
            ...                      # unreachable, failed, no-data or ok (R3)
        ...                          # json.dump to self.get_option("report_path")
        ...                          # one line per host (R4): self._display.display(...)
```

Reference: `lab solution 6.02`.
