"""Callback of exercise 6.02: a compliance report at the end of the run."""
import json
import os

from ansible.plugins.callback import CallbackBase

DOCUMENTATION = r"""
name: cis_report
type: aggregate
short_description: Writes a CIS compliance report at the end of a playbook run
description:
  - Collects the C(cis_compliance) data that a play hands over with C(set_stats) (per host)
    and writes one JSON report for every host of the run, also for hosts that failed or
    could not be reached. Prints one summary line per host after the recap.
  - Needs to be enabled, for example with C(ANSIBLE_CALLBACKS_ENABLED=cis_report).
options:
  report_path:
    description: File the JSON report is written to.
    default: cis-report.json
    env:
      - name: CIS_REPORT_PATH
    ini:
      - section: callback_cis_report
        key: report_path
"""


class CallbackModule(CallbackBase):
    CALLBACK_VERSION = 2.0
    CALLBACK_TYPE = "aggregate"
    CALLBACK_NAME = "cis_report"
    CALLBACK_NEEDS_ENABLED = True

    def v2_playbook_on_stats(self, stats):
        report = {}
        for host in sorted(stats.processed):
            data = stats.custom.get(host, {}).get("cis_compliance")
            if host in stats.dark:
                report[host] = {"status": "unreachable"}
            elif host in stats.failures:
                report[host] = {"status": "failed"}
            elif data is None:
                report[host] = {"status": "no-data"}
            else:
                report[host] = {"status": "ok", "counts": data["counts"], "score": data["score"]}

        path = self.get_option("report_path")
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        with open(path, "w", encoding="utf-8") as out:
            json.dump(report, out, indent=2, sort_keys=True)
            out.write("\n")

        self._display.banner("CIS COMPLIANCE")
        for host, entry in report.items():
            if entry["status"] != "ok":
                line = entry["status"]
            elif entry["score"] is None:
                line = f"score n/a, fail {entry['counts']['fail']}"
            else:
                line = f"score {entry['score']}%, fail {entry['counts']['fail']}"
            self._display.display(f"{host:<26} : {line}")
        self._display.display(f"report: {path}")
