#!/usr/bin/env bash
# Check 6.02 - your filters cis_counts and cis_score compute the right values (also on the data
# types a play hands them), your callback cis_report documents its option, writes a report for
# every host of a run - also one that failed and one that cannot be reached - and stays silent
# unless it is enabled, and your site.yml uses both. Reads the targets only (~2 min).
set -u
work="${LAB_WORK_DIR:-/lab/work}"   # set by lab; CI checks solutions in another work dir
proj="$work/6.02"
inv=/lab/ansible/inventory/hosts.yml
tmp="$(mktemp -d /tmp/lab-602-XXXXXX)"
rc=0
fail() { echo "FAIL: $*"; rc=1; }
export ANSIBLE_NOCOLOR=1 ANSIBLE_FORCE_COLOR=0 NO_COLOR=1

[[ -f "$proj/site.yml" ]] || { fail "missing $proj/site.yml (lab start 6.02 creates it)"; exit 1; }
[[ -d "$proj/filter_plugins" ]] || { fail "missing $proj/filter_plugins/"; exit 1; }
[[ -f "$proj/callback_plugins/cis_report.py" ]] || { fail "missing $proj/callback_plugins/cis_report.py"; exit 1; }

for f in cis_counts cis_score; do
  grep -q "| *$f" "$proj/site.yml" || fail "site.yml does not use the filter $f"
done
[[ $rc -eq 0 ]] || exit 1

echo "--- the filters, called from Python"
python3 - "$proj/filter_plugins" <<'PY' || exit 1
import glob, importlib.util, os, sys
from ansible.errors import AnsibleFilterError

filters = {}
for path in sorted(glob.glob(os.path.join(sys.argv[1], "*.py"))):
    spec = importlib.util.spec_from_file_location("lab602_" + os.path.basename(path)[:-3], path)
    mod = importlib.util.module_from_spec(spec)
    try:
        spec.loader.exec_module(mod)
    except Exception as e:  # noqa: BLE001 - report every import problem
        sys.exit(f"FAIL: {path} cannot be imported: {e!r}")
    if hasattr(mod, "FilterModule"):
        filters.update(mod.FilterModule().filters())
missing = [f for f in ("cis_counts", "cis_score") if f not in filters]
if missing:
    sys.exit(f"FAIL: no filter {', '.join(missing)} in {sys.argv[1]}/*.py (class FilterModule, method filters)")

S = ("pass", "fixed", "fail", "excepted", "out-of-profile", "not-applicable")
def fs(*statuses):
    return [{"id": f"x.{n}", "status": s} for n, s in enumerate(statuses, 1)]
def zero(**kw):
    c = dict.fromkeys(S, 0)
    c.update({k.replace("_", "-"): v for k, v in kw.items()})
    return c
cases = [  # (name, findings, counts, score)
    ("no findings", [], zero(), None),
    ("every status once", fs(*S), zero(**{k.replace("-", "_"): 1 for k in S}), 66),
    ("1 pass, 2 fail", fs("pass", "fail", "fail"), zero(**{"pass": 1, "fail": 2}), 33),
    ("2 pass, 1 fail", fs("pass", "pass", "fail"), zero(**{"pass": 2, "fail": 1}), 66),
    ("only not assessed", fs("excepted", "out-of-profile", "not-applicable"),
     zero(excepted=1, out_of_profile=1, not_applicable=1), None),
    ("1 fixed, 3 fail", fs("fixed", "fail", "fail", "fail"), zero(fixed=1, fail=3), 25),
]
bad = 0
for name, findings, counts, score in cases:
    for f, want in (("cis_counts", counts), ("cis_score", score)):
        try:
            got = filters[f](findings)
        except Exception as e:  # noqa: BLE001
            got = f"exception {e!r}"
        if got != want or (f == "cis_score" and type(got) is not type(want)):
            print(f"FAIL: {f}({name}) = {got!r}, expected {want!r}")
            bad += 1
for f in ("cis_counts", "cis_score"):
    try:
        filters[f](fs("pass", "passed"))
        print(f"FAIL: {f} accepts the unknown status 'passed' - raise AnsibleFilterError")
        bad += 1
    except AnsibleFilterError as e:
        if "passed" not in str(e):
            print(f"FAIL: {f}: the error does not name the unknown status 'passed': {e}")
            bad += 1
    except Exception as e:  # noqa: BLE001
        print(f"FAIL: {f} raises {type(e).__name__} for an unknown status, not AnsibleFilterError")
        bad += 1
if bad:
    sys.exit(1)
print(f"  ok   cis_counts and cis_score: {len(cases)} cases and an unknown status")
PY

echo "--- the filters in a play (Ansible's own data types)"
cat >"$tmp/filters.yml" <<'EOF'
---
- name: Check 6.02 - filters on templated data
  hosts: localhost
  gather_facts: false
  vars:
    statuses: [pass, fail, fail, excepted, pass]
    findings: "{{ statuses | map('community.general.dict_kv', 'status') | list }}"
  tasks:
    - name: Counts and score
      ansible.builtin.assert:
        that:
          - >-
            (findings | cis_counts) == {'pass': 2, 'fixed': 0, 'fail': 2, 'excepted': 1,
            'out-of-profile': 0, 'not-applicable': 0}
          - (findings | cis_score) == 50
          - ([] | cis_score) is none
        quiet: true
EOF
if ANSIBLE_FILTER_PLUGINS="$proj/filter_plugins" ansible-playbook "$tmp/filters.yml" >"$tmp/filters.log" 2>&1; then
  echo "  ok   the filters work on the lists and dicts a play hands them"
else
  grep -E 'msg|ERROR|failed' "$tmp/filters.log" | head -n 6 | sed 's/^/  /'
  fail "the filters fail in a play (output: $tmp/filters.log)"
fi

echo "--- the callback: its documentation"
if ansible-doc -j -t callback -M "$proj/callback_plugins" cis_report >"$tmp/doc.json" 2>"$tmp/doc.err"; then
  python3 - "$tmp/doc.json" <<'PY' || rc=1
import json, sys
doc = json.load(open(sys.argv[1]))["cis_report"]["doc"]
opt = (doc.get("options") or {}).get("report_path") or {}
problems = []
if doc.get("type") not in ("aggregate", "notification"):
    problems.append(f"type is {doc.get('type')!r} - an extra callback is 'aggregate' (or 'notification'), "
                    "the 'stdout' callback is the one that prints the play")
if not opt:
    problems.append("no option report_path in DOCUMENTATION")
else:
    if "CIS_REPORT_PATH" not in [e.get("name") for e in opt.get("env") or []]:
        problems.append("option report_path: no env entry CIS_REPORT_PATH")
    if str(opt.get("default")) != "cis-report.json":
        problems.append(f"option report_path: default is {opt.get('default')!r}, required: cis-report.json")
for p in problems:
    print(f"FAIL: {p}")
if not problems:
    print("  ok   cis_report: aggregate callback, option report_path (CIS_REPORT_PATH, default cis-report.json)")
sys.exit(1 if problems else 0)
PY
else
  sed 's/^/  /' "$tmp/doc.err" | head -n 5
  fail "ansible-doc cannot read the documentation of cis_report (DOCUMENTATION string)"
fi
[[ $rc -eq 0 ]] || exit 1

targets="$(ansible targets --list-hosts 2>/dev/null | tail -n +2 | tr -d ' ' | sort | tr '\n' ' ')"

# report_check <report> <expected json> -> FAIL lines, exit code 1 on a difference
report_check() {
  python3 - "$1" "$2" <<'PY'
import json, sys
try:
    got = json.load(open(sys.argv[1]))
except (OSError, ValueError) as e:
    sys.exit(f"FAIL: no readable report {sys.argv[1]}: {e}")
want = json.load(open(sys.argv[2]))
bad = 0
for host in sorted(set(got) | set(want)):
    g, w = got.get(host), want.get(host)
    if g is None:
        print(f"FAIL: {host}: missing in the report (expected {w})")
    elif w is None:
        print(f"FAIL: {host}: in the report, but not part of the run")
    elif g != w:
        print(f"FAIL: {host}: report says {g}, expected {w}")
    else:
        print(f"  ok   {host}: {w['status']}" + (f", score {w['score']}" if "score" in w else ""))
        continue
    bad += 1
sys.exit(1 if bad else 0)
PY
}

echo "--- your site.yml with the callback enabled"
(cd "$proj" && ANSIBLE_CALLBACKS_ENABLED=cis_report CIS_REPORT_PATH="$tmp/site.json" \
  ansible-playbook site.yml) >"$tmp/site.log" 2>&1 </dev/null
site_rc=$?
if [[ $site_rc -ne 0 ]]; then
  grep -E '^(fatal|ERROR|\[ERROR\])' -A3 "$tmp/site.log" | head -n 12 | sed 's/^/  /'
  fail "ansible-playbook site.yml failed (output: $tmp/site.log)"
elif grep -q "Callback dispatch .* failed for plugin 'cis_report'" "$tmp/site.log"; then
  grep "Callback dispatch" "$tmp/site.log" | head -n 3 | sed 's/^/  /'
  fail "cis_report raised an error - Ansible only warns and the run still ends with 0"
else
  python3 - "$tmp/site.json" $targets <<'PY' || rc=1
import json, sys
try:
    rep = json.load(open(sys.argv[1]))
except (OSError, ValueError) as e:
    sys.exit(f"FAIL: site.yml wrote no readable report: {e}")
bad = 0
for host in sys.argv[2:]:
    e = rep.get(host) or {}
    c = e.get("counts") or {}
    if e.get("status") != "ok" or sum(c.values()) != 7:
        print(f"FAIL: {host}: {e or 'missing'} - expected status ok and counts of the 7 probe controls "
              "(set_stats per host, key cis_compliance with counts and score)")
        bad += 1
if not bad:
    print(f"  ok   site.yml: a report entry with the counts of the 7 controls for each of the {len(sys.argv) - 2} targets")
sys.exit(1 if bad else 0)
PY
  # one summary line per host after the recap (the recap lines themselves contain 'ok=')
  sed -n '/^PLAY RECAP/,$p' "$tmp/site.log" | grep -v 'ok=' >"$tmp/summary.txt"
  miss=""
  for h in $targets; do grep -qE "^${h}[ :].*score" "$tmp/summary.txt" || miss+="$h "; done
  if [[ -z "$miss" ]]; then echo "  ok   a summary line with the score for every target after the recap"
  else fail "no summary line '<host> ... score ...' after the recap for: $miss"; fi
fi

echo "--- the callback on a run with a failed and an unreachable host"
# ghost: no SSH server behind it (unreachable); alpine: an invalid level makes cis_probe fail there
cat >"$tmp/extra.yml" <<'EOF'
all:
  children:
    targets:
      hosts:
        ghost: {ansible_host: 127.0.0.1, ansible_port: 1, ansible_connection: ssh}
        alpine: {check_602_level: 0}
EOF
mkdir -p "$tmp/findings"
cat >"$tmp/run.yml" <<EOF
---
- name: Check 6.02 - cis_probe, your filters and your callback
  hosts: targets
  become: true
  gather_facts: false
  vars:
    # play vars win over inventory vars: the invalid level for alpine comes in this way
    cis_probe_level: "{{ check_602_level | default(2) }}"
    cis_probe_exceptions:
      - {id: "7.1-group", reason: check 6.02}
  roles:
    - role: cis_probe
  tasks:
    - name: Keep the findings for the check
      ansible.builtin.copy:
        content: "{{ cis_probe_findings | to_json }}"
        dest: "$tmp/findings/{{ inventory_hostname }}.json"
        mode: "0644"
      delegate_to: localhost
      become: false
    - name: Hand over counts and score
      ansible.builtin.set_stats:
        data:
          cis_compliance:
            counts: "{{ cis_probe_findings | cis_counts }}"
            score: "{{ cis_probe_findings | cis_score }}"
        per_host: true
        aggregate: false
EOF
ANSIBLE_FILTER_PLUGINS="$proj/filter_plugins" ANSIBLE_CALLBACK_PLUGINS="$proj/callback_plugins" \
  ANSIBLE_CALLBACKS_ENABLED=cis_report CIS_REPORT_PATH="$tmp/run.json" ANSIBLE_TIMEOUT=10 \
  ansible-playbook -i "$inv" -i "$tmp/extra.yml" "$tmp/run.yml" >"$tmp/run.log" 2>&1 </dev/null
# the expected report, computed here from the findings of the same run
python3 - "$tmp/findings" "$tmp/expected.json" $targets <<'PY'
import json, os, sys
S = ("pass", "fixed", "fail", "excepted", "out-of-profile", "not-applicable")
want = {"ghost": {"status": "unreachable"}}
for host in sys.argv[3:]:
    path = os.path.join(sys.argv[1], host + ".json")
    if host == "alpine":
        want[host] = {"status": "failed"}
    elif os.path.exists(path):
        f = json.load(open(path))
        c = {s: sum(1 for x in f if x["status"] == s) for s in S}
        n = c["pass"] + c["fixed"] + c["fail"]
        want[host] = {"status": "ok", "counts": c,
                      "score": (c["pass"] + c["fixed"]) * 100 // n if n else None}
    else:
        want[host] = {"status": "ok (no findings - cis_probe did not run?)"}
json.dump(want, open(sys.argv[2], "w"))
PY
report_check "$tmp/run.json" "$tmp/expected.json" || fail "the report does not match the run (output: $tmp/run.log)"

echo "--- enabling and the default path"
mkdir -p "$tmp/off" "$tmp/on"
# off: ANSIBLE_CALLBACKS_ENABLED unset - an empty value would also silence a callback that
# does not need enabling (measured with ansible-core 2.21 and 2.22)
for mode in off on; do
  enable=(-u ANSIBLE_CALLBACKS_ENABLED)
  [[ $mode == on ]] && enable=(ANSIBLE_CALLBACKS_ENABLED=cis_report)
  (cd "$tmp/$mode" && env -u CIS_REPORT_PATH "${enable[@]}" ANSIBLE_FILTER_PLUGINS="$proj/filter_plugins" \
    ANSIBLE_CALLBACK_PLUGINS="$proj/callback_plugins" \
    ansible-playbook -i "$inv" -l debian "$tmp/run.yml" >"$tmp/$mode.log" 2>&1 </dev/null)
done
if [[ -n "$(ls -A "$tmp/off")" ]]; then
  fail "the callback wrote $(ls "$tmp/off") without being enabled - set CALLBACK_NEEDS_ENABLED = True"
else
  echo "  ok   not enabled: no report"
fi
if [[ -f "$tmp/on/cis-report.json" ]]; then
  echo "  ok   enabled without CIS_REPORT_PATH: cis-report.json in the current directory"
else
  fail "enabled without CIS_REPORT_PATH: no cis-report.json in the current directory (output: $tmp/on.log)"
fi

[[ $rc -eq 0 ]] && rm -rf "$tmp"
exit $rc
