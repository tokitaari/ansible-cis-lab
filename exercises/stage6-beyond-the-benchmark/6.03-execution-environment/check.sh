#!/usr/bin/env bash
# Check 6.03 - your execution-environment.yml reproduces this control node (ansible-core,
# ansible.posix, community.general, cryptography) on an RPM base image, 'ansible-builder create'
# wrote the build context from its current version, and site.yml ran INSIDE the built image
# (ee-run.json: a controller that is not this control node, the same versions, all targets
# reached). The image itself is not visible from here: the report is the proof (~5 s).
set -u
work="${LAB_WORK_DIR:-/lab/work}"   # set by lab; CI checks solutions in another work dir
proj="$work/6.03"
targets="$(ansible targets --list-hosts 2>/dev/null | tail -n +2 | tr -d ' ' | sort | tr '\n' ' ')"

[[ -f "$proj/site.yml" ]] || { echo "FAIL: missing $proj/site.yml (lab start 6.03 creates it)"; exit 1; }
def=""
for f in execution-environment.yml execution-environment.yaml; do
  [[ -f "$proj/$f" ]] && { def="$proj/$f"; break; }
done
[[ -n "$def" ]] || { echo "FAIL: missing $proj/execution-environment.yml"; exit 1; }

python3 - "$def" "$proj" $targets <<'PY'
import glob, importlib.metadata as md, json, os, re, subprocess, sys
import yaml

definition, proj, targets = sys.argv[1], sys.argv[2], sys.argv[3:]
bad = 0
def fail(msg):
    global bad
    print(f"FAIL: {msg}")
    bad += 1
def ok(msg):
    print(f"  ok   {msg}")

# --- the expected values: this control node
import ansible.release
want_core = ansible.release.__version__
want_crypto = md.version("cryptography")
want_coll = {}
for name in ("ansible.posix", "community.general"):
    out = subprocess.run(["ansible-galaxy", "collection", "list", name, "--format", "json"],
                         capture_output=True, text=True).stdout
    try:
        paths = json.loads(out or "{}")
    except ValueError:
        paths = {}
    # the output lists the collection paths in search order: the first one is the one in use
    for coll in paths.values():
        if name in coll:
            want_coll[name] = coll[name]["version"]
            break
os_release = dict(l.split("=", 1) for l in open("/etc/os-release").read().split("\n") if "=" in l)
control_os = os_release.get("NAME", "").strip('"').split()[0]   # Debian
print(f"--- this control node: ansible-core {want_core}, "
      + ", ".join(f"{k} {v}" for k, v in want_coll.items()) + f", cryptography {want_crypto}, {control_os}")

# --- the definition
print(f"--- {os.path.basename(definition)}")
try:
    ee = yaml.safe_load(open(definition)) or {}
except yaml.YAMLError as e:
    sys.exit(f"FAIL: {definition} is not valid YAML: {e}")
if not isinstance(ee, dict):
    sys.exit(f"FAIL: {definition} must be a mapping (version, images, dependencies, ...)")
if ee.get("version") != 3:
    fail(f"version is {ee.get('version')!r} - ansible-builder 3 needs 'version: 3' (without it: schema 1)")
else:
    ok("schema version 3")

base = (((ee.get("images") or {}).get("base_image")) or {}).get("name") or ""
rpm = ("fedora", "centos", "rockylinux", "almalinux", "ubi8", "ubi9", "ubi10", "ansible-automation-platform")
if not base:
    fail("no images.base_image.name")
elif not any(r in base.lower() for r in rpm):
    fail(f"base image {base!r}: ansible-builder supports RPM-based images only (dnf or microdnf), "
         "e.g. Fedora - and ansible-core 2.22 needs Python 3.13 or newer in it")
else:
    ok(f"base image {base}")

deps = ee.get("dependencies") or {}
def norm(spec):
    return re.sub(r"\s+", "", str(spec or ""))
core = str((deps.get("ansible_core") or {}).get("package_pip") or "").strip()
if core != f"ansible-core=={want_core}":
    fail(f"dependencies.ansible_core.package_pip is {core or 'missing'!r}, this control node runs "
         f"ansible-core=={want_core} (without spaces: the Dockerfile hands the value to pip word by word)")
else:
    ok(f"ansible-core=={want_core}")

def load_ref(value):
    """an inline value, or the name of a file next to the definition"""
    if isinstance(value, str) and "\n" not in value.strip() and os.path.isfile(
            os.path.join(os.path.dirname(definition), value.strip())):
        return open(os.path.join(os.path.dirname(definition), value.strip())).read()
    return value

galaxy = load_ref(deps.get("galaxy"))
if isinstance(galaxy, str):
    try:
        galaxy = yaml.safe_load(galaxy)
    except yaml.YAMLError:
        galaxy = None
colls = {}
entries = (galaxy.get("collections") or []) if isinstance(galaxy, dict) else []
for c in entries:
    if isinstance(c, dict) and c.get("name"):
        colls[str(c["name"])] = str(c.get("version") or "")
    elif isinstance(c, str):
        n, _, v = c.partition(":")
        colls[n.strip()] = v.strip()
for name, v in want_coll.items():
    got = colls.get(name)
    if got is None:
        fail(f"dependencies.galaxy does not list the collection {name}")
    elif got.lstrip("=").strip() != v:
        fail(f"{name}: version {got or '(none - the newest)'!r}, this control node has {v}")
    else:
        ok(f"{name} {v}")

py = load_ref(deps.get("python"))
lines = py.splitlines() if isinstance(py, str) else [str(x) for x in py or []]
crypto = [norm(l.split("#")[0]) for l in lines if norm(l.split("#")[0]).lower().startswith("cryptography")]
if crypto != [f"cryptography=={want_crypto}"]:
    fail(f"dependencies.python: cryptography is {crypto or 'not pinned'}, this control node has "
         f"cryptography=={want_crypto} (another version can print a warning on every ansible call)")
else:
    ok(f"cryptography=={want_crypto}")

# --- the build context
print("--- the build context of ansible-builder create")
cfiles = [f for f in (os.path.join(proj, "context", n) for n in ("Dockerfile", "Containerfile")) if os.path.isfile(f)]
cfile = max(cfiles, key=os.path.getmtime) if cfiles else None
if not cfile:
    fail(f"no {proj}/context/Dockerfile - run 'ansible-builder create' in {proj}")
else:
    text = open(cfile).read()
    m = re.search(r'^ARG ANSIBLE_INSTALL_REFS="([^"]*)"', text, re.M)
    if os.path.getmtime(cfile) < os.path.getmtime(definition):
        fail(f"{os.path.relpath(cfile, proj)} is older than {os.path.basename(definition)} - "
             "run 'ansible-builder create' again after every change")
    elif not m or f"ansible-core=={want_core}" not in m.group(1).split():
        fail(f"{os.path.relpath(cfile, proj)} does not install ansible-core=={want_core} "
             f"(ANSIBLE_INSTALL_REFS: {m.group(1) if m else 'missing'})")
    else:
        ok(f"{os.path.relpath(cfile, proj)}, written after the last change of the definition")

# --- the run inside the image
print("--- ee-run.json: site.yml, run inside the execution environment")
report = os.path.join(proj, "ee-run.json")
if not os.path.isfile(report):
    fail("no ee-run.json - on the host: ./lab.sh ee build, then ./lab.sh ee run ansible-playbook work/6.03/site.yml")
    sys.exit(1)
try:
    r = json.load(open(report))
except ValueError as e:
    sys.exit(f"FAIL: ee-run.json is not valid JSON: {e}")
if cfile and os.path.getmtime(report) < os.path.getmtime(cfile):
    fail("ee-run.json is older than the build context - build the image again and run site.yml in it")
ctrl_os = str(r.get("controller_os", ""))
if ctrl_os.split()[:1] == [control_os]:
    fail(f"the controller was {ctrl_os!r} - this control node: site.yml ran here, not in the image "
         "(./lab.sh ee run on the host)")
else:
    ok(f"controller: {ctrl_os}, Python {r.get('controller_python')} - not this control node")
for key, want in (("controller_core", want_core), ("ansible_posix", want_coll.get("ansible.posix")),
                  ("community_general", want_coll.get("community.general"))):
    if str(r.get(key)) != str(want):
        fail(f"ee-run.json: {key} is {r.get(key)!r}, this control node has {want}")
    else:
        ok(f"{key} {want} in the image")
seen = r.get("targets") or {}
missing = [t for t in targets if seen.get(t) in (None, "unreachable")]
if missing:
    fail(f"ee-run.json: no facts from {' '.join(missing)} - the image did not reach them "
         "(network, SSH key, user: ./lab.sh ee run sets them)")
else:
    ok(f"facts from all {len(targets)} targets")
sys.exit(1 if bad else 0)
PY
