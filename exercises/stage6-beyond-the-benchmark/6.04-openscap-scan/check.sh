#!/usr/bin/env bash
# Check 6.04 - your site.yml scans debian, ubuntu, fedora and rocky with the CIS Level 1 server
# profile, fetches results and reports, stops when a scan itself fails, and writes a summary
# that agrees with the results - a host without one evaluated rule is 'no-result', not 'pass'.
# Installs the scanner on the four hosts, changes no setting there (~2 min).
set -u
work="${LAB_WORK_DIR:-/lab/work}"   # set by lab; CI checks solutions in another work dir
proj="$work/6.04"
tmp="$(mktemp -d /tmp/lab-604-XXXXXX)"
rc=0
fail() { echo "FAIL: $*"; rc=1; }
export ANSIBLE_NOCOLOR=1 ANSIBLE_FORCE_COLOR=0 NO_COLOR=1

if [[ ! -r /opt/cac/ds/ssg-debian13-ds.xml ]]; then
  fail "/opt/cac/ds is missing - the control node is older than this exercise. On the host: ./lab.sh up"
  exit 1
fi
[[ -f "$proj/site.yml" ]] || { fail "missing $proj/site.yml"; exit 1; }
cd "$proj" || exit 1

echo "--- a scan that cannot run must fail the play (debian, a profile that does not exist)"
if ansible-playbook site.yml --limit debian -e scan_profile=no_such_profile >"$tmp/broken.log" 2>&1; then
  fail "site.yml ends green although oscap found no profile 'no_such_profile' (exit code 1):"
  echo "      accept the exit codes 0 and 2 only, and take the profile from the variable scan_profile"
else
  echo "  ok   the play fails"
fi

echo "--- your site.yml on all four hosts"
touch "$tmp/start"
if ! ansible-playbook site.yml >"$tmp/site.log" 2>&1; then
  grep -A4 -E '^(fatal|failed)|ERROR' "$tmp/site.log" | head -n 15 | sed 's/^/  /'
  fail "site.yml failed (output: $tmp/site.log)"
  exit 1
fi
echo "  ok   site.yml ran"

echo "--- results, reports and summary"
python3 - "$proj" "$tmp/start" <<'PY' || rc=1
import collections, json, os, sys
import xml.etree.ElementTree as ET
proj, start = sys.argv[1], os.path.getmtime(sys.argv[2])
X = "{http://checklists.nist.gov/xccdf/1.2}"
PRE = "xccdf_org.ssgproject.content_profile_"
WANT = {"debian": PRE + "cis_level1_server", "ubuntu": PRE + "cis_level1_server",
        "fedora": PRE + "cis_server_l1", "rocky": PRE + "cis_server_l1"}
# debian and ubuntu share the profile id: the benchmark tells whose data stream it was
BENCH = {"debian": "DEBIAN-13", "ubuntu": "UBUNTU_26-04", "fedora": "FEDORA"}
bad = 0
def fail(msg):
    global bad
    bad += 1
    print(f"FAIL: {msg}")
try:
    summary = json.load(open(f"{proj}/summary.json"))
except (OSError, ValueError) as e:
    summary = {}
    fail(f"summary.json cannot be read: {e}")
if not isinstance(summary, dict):
    sys.exit("FAIL: summary.json must be an object with one key per host")
if summary and sorted(summary) != sorted(WANT):
    fail(f"summary.json has the hosts {sorted(summary)}, expected {sorted(WANT)}")
for host, profile in WANT.items():
    res, html = f"{proj}/reports/{host}-results.xml", f"{proj}/reports/{host}.html"
    for path in (res, html):
        if not os.path.isfile(path) or os.path.getmtime(path) < start:
            fail(f"{host}: {path} is missing or was not written by this run")
    if os.path.isfile(html) and "<html" not in open(html, encoding="utf-8").read(4096).lower():
        fail(f"{host}: {html} is not an HTML report")
    if not os.path.isfile(res):
        continue
    try:
        root = ET.parse(res).getroot()
        result = next(root.iter(X + "TestResult"))
    except (ET.ParseError, StopIteration):
        fail(f"{host}: {res} holds no XCCDF TestResult (oscap ... --results)")
        continue
    got = result.find(X + "profile")
    if got is None or got.get("idref") != profile:
        fail(f"{host}: scanned with {None if got is None else got.get('idref')}, expected {profile}")
    bench = root.get("id", "").replace("xccdf_org.ssgproject.content_benchmark_", "")
    if bench != BENCH.get(host, bench):
        fail(f"{host}: scanned with the content for {bench}, expected {BENCH[host]} - wrong data stream")
    counts = collections.Counter(r.findtext(X + "result") for r in result.iter(X + "rule-result"))
    del counts["notselected"]
    evaluated = sum(counts[s] for s in ("pass", "fail", "error", "unknown"))
    verdict = "no-result" if not evaluated else "pass" if evaluated == counts["pass"] else "fail"
    entry = summary.get(host) or {}
    mine = {k: v for k, v in (entry.get("counts") or {}).items() if v}
    want = {"profile": profile, "counts": dict(counts), "evaluated": evaluated, "verdict": verdict}
    have = dict(entry, counts=mine)
    for key, value in want.items():
        if have.get(key) != value:
            fail(f"{host}: {key} in summary.json is {have.get(key)!r}, the results say {value!r}")
    print(f"  {host:7} {verdict:9} evaluated {evaluated} of {sum(counts.values())}: "
          + ", ".join(f"{k} {v}" for k, v in sorted(counts.items())))
sys.exit(1 if bad else 0)
PY
rm -f "$tmp/start"
[[ $rc -eq 0 ]] && rm -rf "$tmp"
exit $rc
