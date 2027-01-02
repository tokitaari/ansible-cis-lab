#!/usr/bin/env bash
# Check 6.05 - your site.yml scans debian, ubuntu and fedora with a tailored profile that holds
# exactly the three required deviations, each with its reason, stops when oscap ignores a
# deviation, and exports a playbook with the fixes of the failed rules without running it.
# Needs the scanner from 6.04, changes no setting on the hosts (~2 min).
set -u
work="${LAB_WORK_DIR:-/lab/work}"   # set by lab; CI checks solutions in another work dir
proj="$work/6.05"
tmp="$(mktemp -d /tmp/lab-605-XXXXXX)"
rc=0
fail() { echo "FAIL: $*"; rc=1; }
export ANSIBLE_NOCOLOR=1 ANSIBLE_FORCE_COLOR=0 NO_COLOR=1

if [[ ! -r /opt/cac/ds/ssg-debian13-ds.xml ]]; then
  fail "/opt/cac/ds is missing - the control node is older than this exercise. On the host: ./lab.sh up"
  exit 1
fi
for f in site.yml deviations.yml; do
  [[ -f "$proj/$f" ]] || { fail "missing $proj/$f"; exit 1; }
done
cd "$proj" || exit 1

echo "--- a deviation that oscap ignores must fail the play (debian, one misspelled name each)"
# typo <rule D1> <value D3>: all three deviations, so that only the spelling can fail the play
typo() {
  cat >"$tmp/typo.yml" <<EOF
---
deviations:
  - rule: $1
    selected: false
    reason: Check 6.05 - deviation D1 of the exercise
  - rule: no_nologin_in_shells
    selected: true
    reason: Check 6.05 - deviation D2 of the exercise
  - value: $2
    selector: "077"
    reason: Check 6.05 - deviation D3 of the exercise
EOF
  ansible-playbook site.yml --limit debian -e "@$tmp/typo.yml" >"$tmp/typo.log" 2>&1
}
if typo use_pam_wheel_group_for_sudo var_accounts_user_umask; then
  fail "site.yml ends green although the rule 'use_pam_wheel_group_for_sudo' does not exist:"
  echo "      oscap only warns on stderr (does not exist in Benchmark) - make that a failure,"
  echo "      and build the tailoring file from the variable deviations"
else
  echo "  ok   a misspelled rule fails the play"
fi
if typo use_pam_wheel_group_for_su var_accounts_user_umaks; then
  fail "site.yml ends green although the value 'var_accounts_user_umaks' does not exist:"
  echo "      oscap says nothing - look for every value of deviations in the results (set-value)"
else
  echo "  ok   a misspelled value fails the play"
fi

echo "--- your site.yml on all three hosts"
touch "$tmp/start"
if ! ansible-playbook site.yml >"$tmp/site.log" 2>&1; then
  grep -A4 -E '^(fatal|failed)|ERROR' "$tmp/site.log" | head -n 15 | sed 's/^/  /'
  fail "site.yml failed (output: $tmp/site.log)"
  exit 1
fi
echo "  ok   site.yml ran"

echo "--- tailoring, results and remediation"
python3 - "$proj" "$tmp/start" <<'PY' || rc=1
import os, sys, yaml
import xml.etree.ElementTree as ET
proj, start = sys.argv[1], os.path.getmtime(sys.argv[2])
X = "{http://checklists.nist.gov/xccdf/1.2}"
PRE = "xccdf_org.ssgproject.content_"
MINE = PRE + "profile_lab_cis_l1"
BASE = {"debian": "cis_level1_server", "ubuntu": "cis_level1_server", "fedora": "cis_server_l1"}
OFF, ON, UMASK = "use_pam_wheel_group_for_su", "no_nologin_in_shells", "var_accounts_user_umask"
bad = 0
def fail(msg):
    global bad
    bad += 1
    print(f"FAIL: {msg}")

class Loader(yaml.SafeLoader):
    """Read the generated playbook without resolving its tags."""
Loader.add_multi_constructor("!", lambda loader, suffix, node: loader.construct_scalar(node))

for host, base in BASE.items():
    before = bad
    tail, res = f"{proj}/tailoring/{host}.xml", f"{proj}/reports/{host}-results.xml"
    html, fix = f"{proj}/reports/{host}.html", f"{proj}/remediation/{host}.yml"
    missing = [p for p in (tail, res, html, fix) if not os.path.isfile(p)]
    for path in missing:
        fail(f"{host}: missing {path}")
    for path in (res, html, fix):
        if path not in missing and os.path.getmtime(path) < start:
            fail(f"{host}: {path} was not written by this run")
    if missing:
        continue
    # the tailoring file
    try:
        profiles = list(ET.parse(tail).iter(X + "Profile"))
    except ET.ParseError as e:
        fail(f"{host}: {tail} is not well-formed XML: {e}")
        continue
    if len(profiles) != 1 or profiles[0].get("id") != MINE:
        fail(f"{host}: {tail} must hold one Profile with the id {MINE}")
        continue
    prof = profiles[0]
    if prof.get("extends") != f"{PRE}profile_{base}":
        fail(f"{host}: the profile extends {prof.get('extends')}, expected {PRE}profile_{base}")
    found = {}
    for el in prof:
        tag = el.tag.replace(X, "")
        if tag not in ("select", "refine-value", "set-value"):
            continue
        name = el.get("idref", "").replace(PRE, "")
        found[name] = el.get("selected") or el.get("selector") or (el.text or "").strip()
        if len((el.findtext(X + "remark") or "").split()) < 3:
            fail(f"{host}: {name} has no reason - a <remark> of at least three words inside the "
                 f"{tag} element" + (" (set-value cannot hold one, refine-value can)" if tag == "set-value" else ""))
    want = {f"rule_{OFF}": ("false", "0"), f"rule_{ON}": ("true", "1"), f"value_{UMASK}": ("077",)}
    for name, values in want.items():
        if found.get(name) not in values:
            fail(f"{host}: {name} is {found.get(name)!r} in the tailoring file, expected {values[0]!r}")
    for name in sorted(set(found) - set(want)):
        fail(f"{host}: {name} is a deviation nobody asked for")
    # the results
    result = next(ET.parse(res).iter(X + "TestResult"), None)
    if result is None:
        fail(f"{host}: {res} holds no XCCDF TestResult")
        continue
    got = result.find(X + "profile")
    if got is None or got.get("idref") != MINE:
        fail(f"{host}: scanned with {None if got is None else got.get('idref')}, expected {MINE}")
    rules = {r.get("idref").replace(PRE + "rule_", ""): r.findtext(X + "result")
             for r in result.iter(X + "rule-result")}
    if rules.get(OFF) != "notselected":
        fail(f"{host}: {OFF} is {rules.get(OFF)!r} in the results, expected 'notselected'")
    if rules.get(ON) not in ("pass", "fail"):
        fail(f"{host}: {ON} is {rules.get(ON)!r} in the results, expected 'pass' or 'fail'")
    umask = [v.text for v in result.iter(X + "set-value") if v.get("idref") == f"{PRE}value_{UMASK}"]
    if umask != ["077"]:
        fail(f"{host}: the scan used the umask {umask}, expected ['077']")
    # the generated playbook
    failed = {name for name, state in rules.items() if state == "fail"}
    try:
        plays = yaml.load(open(fix, encoding="utf-8"), Loader=Loader)
        tasks = [t for play in plays for t in play.get("tasks") or []]
    except (yaml.YAMLError, TypeError, AttributeError) as e:
        fail(f"{host}: {fix} is not a playbook: {e}")
        continue
    tags = {str(tag) for t in tasks for tag in t.get("tags") or []}
    if not tags & failed:
        fail(f"{host}: {fix} fixes none of the {len(failed)} failed rules")
    extra = sorted(tags & {name for name, state in rules.items() if state not in ("fail", "error", "unknown")})
    if extra:
        fail(f"{host}: {fix} also fixes rules that did not fail, e.g. {', '.join(extra[:3])} - "
             "generate it from the results (--result-id), not from the profile")
    if bad == before:
        print(f"  ok   {host}: 3 deviations with reasons, {len(failed)} failed rules, "
              f"{len(tasks)} tasks in the remediation playbook")
sys.exit(1 if bad else 0)
PY
[[ $rc -eq 0 ]] && rm -rf "$tmp"
exit $rc
