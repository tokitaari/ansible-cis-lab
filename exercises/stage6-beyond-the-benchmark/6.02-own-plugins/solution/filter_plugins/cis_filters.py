"""Filters for the compliance report of exercise 6.02.

A finding is a dict with at least 'id' and 'status' (cis_findings of the 5.01 role and
cis_probe_findings of the role cis_probe are lists of them).
"""
from ansible.errors import AnsibleFilterError

STATUSES = ("pass", "fixed", "fail", "excepted", "out-of-profile", "not-applicable")


def cis_counts(findings):
    """Number of findings per status - every status, also those with 0."""
    counts = dict.fromkeys(STATUSES, 0)
    for finding in findings:
        status = finding.get("status")
        if status not in counts:
            raise AnsibleFilterError(
                f"cis_counts: finding {finding.get('id')!r} has the unknown status {status!r}"
                f" (known: {', '.join(STATUSES)})")
        counts[status] += 1
    return counts


def cis_score(findings):
    """Percent of the assessed controls that comply: (pass + fixed) / (pass + fixed + fail),
    rounded down. None when no control was assessed."""
    counts = cis_counts(findings)
    assessed = counts["pass"] + counts["fixed"] + counts["fail"]
    if assessed == 0:
        return None
    return (counts["pass"] + counts["fixed"]) * 100 // assessed


class FilterModule:
    """Ansible looks for this class in every file of a filter_plugins directory."""

    def filters(self):
        return {"cis_counts": cis_counts, "cis_score": cis_score}
