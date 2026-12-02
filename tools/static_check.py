#!/usr/bin/env python3
"""Container-free consistency checks for the lab repository.

Called by tools/static-check.sh (which also runs yamllint and ansible-lint):
    python3 tools/static_check.py [meta] [parity] [links] [controls] [lessons]
Without arguments all checks run. Exit code 1 if any check reports a failure.

  meta      meta.yml schema (incl. requires: earlier, known ids), exercise layout,
            solve/hosts vs. solution and check,
            README header table and INDEX rows vs. meta.yml; the INDEX lesson column vs. the
            lesson headers
  parity    every EN Markdown file has a DE twin (*.de.md) with the same structure;
            bash/yaml/... code blocks hold the same code (comments may be translated); a link to
            a heading is compared by the heading's position, so its anchor may be translated;
            every table row has the same number of cells; every heading keeps its language-neutral
            tokens (code spans and words with a digit such as 3.01 or L07 - the rest is translated)
  links     relative Markdown links (and #anchors) resolve; a DE page links German twins, an
            EN page no German page (the language switch line excepted)
  controls  cis-catalogue/controls.yml schema and cross-references to the exercises
  lessons   docs/lessons/LNN-slug(.de).md: title, language switch, header table (exercises,
            CIS ids, reading time, earlier lessons - all known, sorted), the eight fixed
            sections, self-check questions with one folded answer each; EN/DE header values
            equal. TEMPLATE(.de).md: structure only. docs/LEARNING_PATH(.de).md: the lesson
            table lists every lesson with title, link, exercises and reading time of its header.
            A *.md in docs/lessons/ that git does not track gives a WARN (the gate reads tracked
            files only); the exit code stays 0
"""
import collections
import os
import posixpath
import re
import subprocess
import sys
import unicodedata

import yaml

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), os.pardir))
EX_ROOT = os.path.join(ROOT, "exercises")

# EN Markdown files that intentionally have no DE twin.
PARITY_EXEMPT = {
    "CHANGELOG.md": "release notes are English only",
}

failures = collections.Counter()


quiet = set()  # checks that run only as a prerequisite of another one


def fail(check, msg):
    failures[check] += 1
    if check not in quiet:
        print(f"FAIL [{check}] {msg}")


def warn(check, msg):
    """A hint that does not change the exit code."""
    print(f"WARN [{check}] {msg}")


def rel(path):
    return os.path.relpath(path, ROOT)


def tracked_files():
    """Files tracked by git; falls back to a directory walk (e.g. no git in the container)."""
    try:
        out = subprocess.run(["git", "-C", ROOT, "ls-files", "-z"], capture_output=True,
                             check=True).stdout.decode()
        files = [f for f in out.split("\0") if f]
        if files:
            return sorted(f for f in files if os.path.exists(os.path.join(ROOT, f)))
    except (OSError, subprocess.CalledProcessError):
        pass
    skip = {".git", "work", ".lab", ".ansible", "__pycache__", "pdf"}
    files = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [d for d in dirnames if d not in skip]
        files += [rel(os.path.join(dirpath, f)) for f in filenames]
    return sorted(files)


def untracked_files(where):
    """Files below `where` that git does not track and does not ignore (none without git)."""
    try:
        out = subprocess.run(["git", "-C", ROOT, "ls-files", "--others", "--exclude-standard", "-z",
                              "--", where], capture_output=True, check=True).stdout.decode()
    except (OSError, subprocess.CalledProcessError):
        return []
    return sorted(f for f in out.split("\0") if f)


def load_yaml(path):
    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh)


def read(path):
    with open(path, encoding="utf-8") as fh:
        return fh.read()


# --------------------------------------------------------------------------- exercises

EX_DIR_RE = re.compile(r"^stage(\d)-[a-z0-9-]+/(\d\.\d\d)-([a-z0-9]+(?:-[a-z0-9]+)*)$")
ID_RE = re.compile(r"^\d\.\d\d$")  # exercise id, e.g. 3.01 (also the format id_key() parses)


def exercises():
    """[(dir, meta)] for every exercise directory, sorted by id."""
    out = []
    for stage in sorted(os.listdir(EX_ROOT)):
        sdir = os.path.join(EX_ROOT, stage)
        if not (stage.startswith("stage") and os.path.isdir(sdir)):
            continue
        for name in sorted(os.listdir(sdir)):
            d = os.path.join(sdir, name)
            if not os.path.isdir(d):
                continue
            mfile = os.path.join(d, "meta.yml")
            if not os.path.isfile(mfile):
                fail("meta", f"{rel(d)}: meta.yml missing")
                continue
            try:
                m = load_yaml(mfile)
            except yaml.YAMLError as exc:
                fail("meta", f"{rel(mfile)}: invalid YAML: {exc}")
                continue
            out.append((d, m if isinstance(m, dict) else {}))
    return out


# --------------------------------------------------------------------------- meta

META_KEYS = ["id", "slug", "stage", "stage_name", "stage_name_de", "title", "difficulty",
             "minutes", "cis", "hosts", "requires", "concepts", "idempotency", "solve"]
# optional, after solve: a command tools/run-solutions.sh runs on the host (6.03: Docker)
META_OPTIONAL = ["host_solve"]


def meta_keys_ok(m):
    keys = list(m)
    return keys[:len(META_KEYS)] == META_KEYS and keys[len(META_KEYS):] in ([], META_OPTIONAL)
EX_FILES = ["README.md", "README.de.md", "HINTS.md", "HINTS.de.md",
            "EXPLANATION.md", "EXPLANATION.de.md"]
HINT_HEADINGS = {"HINTS.md": "Hint", "HINTS.de.md": "Hinweis"}


def is_str(v):
    return isinstance(v, str) and v.strip() != ""


def stars(n):
    return "★" * n + "☆" * (5 - n)


def plays(path):
    try:
        data = load_yaml(path)
    except (OSError, yaml.YAMLError):
        return []
    return [p for p in data or [] if isinstance(p, dict) and "hosts" in p]


def table_rows(text):
    """Data rows of all Markdown tables: list of cell lists."""
    rows = []
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("|") and s.endswith("|") and not re.fullmatch(r"\|[\s:|-]+\|", s):
            rows.append([c.strip() for c in s[1:-1].split("|")])
    return rows


def check_meta():
    exs = exercises()
    seen = {}
    stage_names = {}
    requires = {}
    for d, m in exs:
        r = rel(d)
        keys = list(m)
        if not meta_keys_ok(m):
            missing = [k for k in META_KEYS if k not in m]
            extra = [k for k in keys if k not in META_KEYS + META_OPTIONAL]
            if missing or extra:
                fail("meta", f"{r}/meta.yml: missing keys {missing}, unknown keys {extra}")
                continue
            fail("meta", f"{r}/meta.yml: key order differs from {META_KEYS} (+ optional {META_OPTIONAL})")
        mid = m["id"]
        match = EX_DIR_RE.match(os.path.relpath(d, EX_ROOT))
        if not isinstance(mid, str) or not match:
            fail("meta", f"{r}: directory must be stage<N>-<name>/<N.NN>-<slug>, id a quoted string")
            continue
        if not ID_RE.match(mid):
            # report and skip: everything below (stage prefix, requires order) parses the id
            fail("meta", f"{r}: id {mid!r} must look like '<stage>.<NN>', e.g. '3.01'")
            continue
        if (match.group(2), match.group(3)) != (mid, m["slug"]):
            fail("meta", f"{r}: directory name != '<id>-<slug>' ({mid}-{m['slug']})")
        if not (m["stage"] == int(match.group(1)) == int(mid[0])):
            fail("meta", f"{r}: stage {m['stage']!r} != stage directory / id prefix")
        if mid in seen:
            fail("meta", f"{r}: id {mid} also used by {seen[mid]}")
        seen[mid] = r
        names = (m["stage_name"], m["stage_name_de"])
        if not all(is_str(n) for n in names):
            fail("meta", f"{r}: stage_name / stage_name_de must be non-empty strings")
        elif stage_names.setdefault(m["stage"], names) != names:
            fail("meta", f"{r}: stage names {names} differ from {stage_names[m['stage']]}")
        t = m["title"]
        if not (isinstance(t, dict) and set(t) == {"en", "de"} and all(is_str(v) for v in t.values())):
            fail("meta", f"{r}: title must have exactly the non-empty keys en, de")
        if not (type(m["difficulty"]) is int and 1 <= m["difficulty"] <= 5):
            fail("meta", f"{r}: difficulty must be an integer 1-5")
        if not (type(m["minutes"]) is int and m["minutes"] > 0):
            fail("meta", f"{r}: minutes must be a positive integer")
        c = m["cis"]
        if not (isinstance(c, dict) and set(c) == {"section", "level"} and all(is_str(v) for v in c.values())):
            fail("meta", f"{r}: cis must have exactly the string keys section, level")
        if not is_str(m["hosts"]):
            fail("meta", f"{r}: hosts must be a non-empty string")
        rq = m["requires"]
        if not (isinstance(rq, list) and all(is_str(x) for x in rq)):
            fail("meta", f"{r}: requires must be a list of exercise ids (strings), [] for none")
        else:
            requires[r] = (mid, rq)
        cc = m["concepts"]
        if not (isinstance(cc, list) and cc and all(is_str(x) for x in cc)):
            fail("meta", f"{r}: concepts must be a non-empty list of strings")
        if type(m["idempotency"]) is not bool:
            fail("meta", f"{r}: idempotency must be true or false")
        if not is_str(m["solve"]):
            fail("meta", f"{r}: solve must be a non-empty string")
            continue
        if "host_solve" in m and not is_str(m["host_solve"]):
            fail("meta", f"{r}: host_solve must be a non-empty string")
        check_layout(d, m)
    check_requires(requires, seen)
    check_readme_headers(exs)
    check_index(exs)
    return exs


def id_key(i):
    return tuple(int(x) for x in i.split("."))


def check_requires(requires, seen):
    """requires = direct technical prerequisites (target state, files in work/), not the
    didactic order: known ids, earlier than the exercise itself (no cycles), sorted, unique."""
    for r, (mid, rq) in requires.items():
        unknown = [x for x in rq if x not in seen]
        if unknown:
            fail("meta", f"{r}: requires unknown exercise ids {unknown}")
            continue
        later = [x for x in rq if id_key(x) >= id_key(mid)]
        if later:
            fail("meta", f"{r}: requires {later} - only earlier exercises can be prerequisites")
        if rq != sorted(set(rq), key=id_key):
            fail("meta", f"{r}: requires must be sorted and free of duplicates")


def check_layout(d, m):
    r = rel(d)
    for f in EX_FILES:
        if not os.path.isfile(os.path.join(d, f)):
            fail("meta", f"{r}: {f} missing")
    checks = [f for f in ("check.yml", "check.sh") if os.path.isfile(os.path.join(d, f))]
    if len(checks) != 1:
        fail("meta", f"{r}: needs exactly one of check.yml / check.sh (found {checks or 'none'})")
    sol = os.path.join(d, "solution")
    if not os.path.isdir(sol):
        fail("meta", f"{r}: solution/ missing")
    for f, word in HINT_HEADINGS.items():
        p = os.path.join(d, f)
        if os.path.isfile(p):
            got = re.findall(r"^## (.+?)\s*$", read(p), re.M)
            want = [f"{word} {i}" for i in (1, 2, 3)]
            if got != want:
                fail("meta", f"{r}/{f}: headings {got} != {want}")
    # solve: the referenced file exists in solution/; the play runs on meta.hosts
    tokens = m["solve"].split()
    target = None
    if tokens[0] == "ansible-playbook":
        target = next((t for t in tokens[1:] if t.endswith((".yml", ".yaml"))), None)
        if not target:
            fail("meta", f"{r}: solve runs ansible-playbook without a playbook file")
    elif tokens[0] == "bash" and len(tokens) > 1:
        target = tokens[1]
    if target and not os.path.isfile(os.path.join(sol, target)):
        fail("meta", f"{r}: solve references solution/{target}, which does not exist")
    elif target and target.endswith((".yml", ".yaml")):
        # meta.hosts is a play's hosts, or the --limit of the solve command (4.02: -l debian)
        hosts = [p["hosts"] for p in plays(os.path.join(sol, target))]
        limit = [b for a, b in zip(tokens, tokens[1:]) if a in ("-l", "--limit")]
        if m["hosts"] not in hosts + limit:
            fail("meta", f"{r}: hosts '{m['hosts']}' is neither a play in solution/{target} "
                         f"({hosts}) nor the --limit of solve")


def check_readme_headers(exs):
    for d, m in exs:
        if not meta_keys_ok(m):
            continue
        for f, lang, title, stage, minutes in (
                ("README.md", "en", m["title"].get("en"), m["stage_name"], f"~{m['minutes']} min"),
                ("README.de.md", "de", m["title"].get("de"), m["stage_name_de"], f"~{m['minutes']} Min.")):
            p = os.path.join(d, f)
            if not os.path.isfile(p):
                continue
            text = read(p)
            first = text.splitlines()[0] if text else ""
            if first != f"# {m['id']} - {title}":
                fail("meta", f"{rel(p)}: first line must be '# {m['id']} - {title}'")
            rows = table_rows(text)
            want = [stage, stars(m["difficulty"]), minutes,
                    f"{m['cis']['section']} ({m['cis']['level']})", f"`{m['hosts']}`"]
            if len(rows) < 2 or rows[1] != want:
                got = rows[1] if len(rows) > 1 else None
                fail("meta", f"{rel(p)}: header table {got} != meta.yml {want} ({lang})")


def check_index(exs):
    lesson_map = [(lid, stem, [x.strip() for x in cells[0].split(",")])
                  for lid, stem, _, cells in lesson_headers("en")]
    for f, lang, suffix in (("INDEX.md", "en", ".md"), ("INDEX.de.md", "de", ".de.md")):
        p = os.path.join(EX_ROOT, f)
        if not os.path.isfile(p):
            fail("meta", f"exercises/{f} missing")
            continue
        rows = {}
        for row in table_rows(read(p)):
            if re.fullmatch(r"\d\.\d\d", row[0]):
                if row[0] in rows:
                    fail("meta", f"exercises/{f}: {row[0]} listed twice")
                rows[row[0]] = row
        for d, m in exs:
            if not meta_keys_ok(m):  # already reported; do not report its row as orphaned
                rows.pop(m.get("id"), None)
                continue
            row = rows.pop(m["id"], None)
            link = os.path.relpath(os.path.join(d, "README" + suffix), EX_ROOT)
            lessons = ", ".join(f"[{lid}]({posixpath.join('../docs/lessons', stem + suffix)})"
                                for lid, stem, ex in lesson_map if m["id"] in ex) or "-"
            want = [m["id"], f"[{m['title'].get(lang)}]({link})", stars(m["difficulty"]),
                    f"~{m['minutes']} min", m["cis"]["section"], f"`{m['hosts']}`", lessons]
            if row != want:
                fail("meta", f"exercises/{f}: row {row} != meta.yml {want}")
        for extra in rows:
            fail("meta", f"exercises/{f}: row {extra} has no exercise directory")


# --------------------------------------------------------------------------- markdown

FENCE_RE = re.compile(r"^\s*(```+|~~~+)\s*([^\s`]*)")
INLINE_LINK_RE = re.compile(r"!?\[(?:[^\]\[]|\[[^\]]*\])*\]\(\s*<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\s*\)")
REF_DEF_RE = re.compile(r"^\s{0,3}\[[^\]]+\]:\s+<?(\S+?)>?(?:\s+.*)?$")
LIST_RE = re.compile(r"^\s*(?:[-*+]|\d+[.)])\s+")


PARITY_MARKER = "<!-- parity: lang-specific -->"


def md_scan(text):
    """Split Markdown into (prose lines, code blocks [(info, lines, marked)]).

    marked: the last non-blank line before the fence is PARITY_MARKER.
    """
    prose, blocks, fence, info, body, marked, last = [], [], None, "", [], False, ""
    for line in text.splitlines():
        m = FENCE_RE.match(line)
        if fence is None and m:
            fence, info, body = m.group(1)[0] * len(m.group(1)), m.group(2), []
            marked = last == PARITY_MARKER
        elif fence is not None and line.strip().startswith(fence) and line.strip().strip(fence[0]) == "":
            blocks.append((info, body, marked))
            fence, last = None, ""
        elif fence is not None:
            body.append(line)
        else:
            prose.append(line)
            if line.strip():
                last = line.strip()
    if fence is not None:
        blocks.append((info + " (unclosed)", body, marked))
    return prose, blocks


def code_without_comments(lines):
    """Code lines without '#' comments (full-line or after whitespace) and blank lines."""
    out = []
    for line in lines:
        line = re.sub(r"(^|\s)#.*$", "", line).rstrip()
        if line:
            out.append(line)
    return out


def strip_code_spans(line):
    return re.sub(r"(`+).*?\1", "", line)


def md_links(text):
    prose, _ = md_scan(text)
    links = []
    for line in prose:
        line = strip_code_spans(line)
        m = REF_DEF_RE.match(line)
        if m:
            links.append(m.group(1))
        links += INLINE_LINK_RE.findall(line)
    return links


def heading_ordinal(target, src):
    """'file.md#anchor' -> 'file.md#@<n>' (n = position of the heading the anchor names), so that
    an EN link and its DE twin compare equal although the DE heading - and its anchor - is
    translated. Unresolvable targets stay as they are (the links check reports them)."""
    path, _, frag = target.partition("#")
    if not frag or re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I):
        return target
    dest = os.path.normpath(os.path.join(os.path.dirname(src), path)) if path else src
    if not (dest.endswith(".md") and os.path.isfile(dest)):
        return target
    order = anchor_order(dest)
    return f"{path}#@{order.index(frag)}" if frag in order else target


def md_structure(text, src=None):
    prose, blocks = md_scan(text)
    headings, lists, rows = [], 0, 0
    for line in prose:
        m = re.match(r"^(#{1,6})\s", line)
        if m:
            headings.append(len(m.group(1)))
        elif LIST_RE.match(line):
            lists += 1
        elif line.strip().startswith("|"):
            rows += 1
    targets = [heading_ordinal(t, src) for t in md_links(text)] if src else md_links(text)
    links = sorted(re.sub(r"\.de\.md(?=$|#)", ".md", t) for t in targets)
    return {
        "heading levels": headings,
        "list items": lists,
        "table lines": rows,
        "code blocks (info strings)": [i for i, _, _ in blocks],
        "link targets (.de.md -> .md)": links,
    }


def check_parity(files):
    md = [f for f in files if f.endswith(".md")]
    have = set(md)
    for f in md:
        if f.endswith(".de.md"):
            if f[:-6] + ".md" not in have:
                fail("parity", f"{f}: no EN original {f[:-6]}.md")
            continue
        de = f[:-3] + ".de.md"
        if de not in have:
            if f not in PARITY_EXEMPT:
                fail("parity", f"{f}: no DE version {de}")
            continue
        if f in PARITY_EXEMPT:
            fail("parity", f"{f}: listed in PARITY_EXEMPT but {de} exists - remove the entry")
        en_t, de_t = read(os.path.join(ROOT, f)), read(os.path.join(ROOT, de))
        en_s = md_structure(en_t, os.path.join(ROOT, f))
        de_s = md_structure(de_t, os.path.join(ROOT, de))
        for key in en_s:
            if en_s[key] != de_s[key]:
                fail("parity", f"{f} vs {de}: {key} differ: {short(en_s[key])} vs {short(de_s[key])}")
        if en_s["table lines"] == de_s["table lines"]:
            check_table_cells(f, de, en_t, de_t)
        if en_s["heading levels"] == de_s["heading levels"]:
            check_heading_tokens(f, de, en_t, de_t)
        if en_s["code blocks (info strings)"] == de_s["code blocks (info strings)"]:
            check_code_parity(f, de, md_scan(en_t)[1], md_scan(de_t)[1])
    for f in PARITY_EXEMPT:
        if f not in have:
            fail("parity", f"PARITY_EXEMPT lists {f}, which does not exist - remove the entry")


def table_cells(line):
    """Number of cells of a table row; a '|' in a code span or escaped as '\\|' is no separator."""
    s = re.sub(r"(`+).*?\1", lambda m: m.group(0).replace("|", "\0"), line.strip())
    s = s.replace("\\|", "\0")[1:]
    return (s[:-1] if s.endswith("|") else s).count("|") + 1


def check_table_cells(en, de, en_t, de_t):
    """Table lines are only counted by md_structure; the cell count of every row must match too
    (a dropped or added cell shifts a column without changing the line count)."""
    rows = [[l for l in md_scan(t)[0] if l.strip().startswith("|")] for t in (en_t, de_t)]
    for n, (a, b) in enumerate(zip(*rows), 1):
        if table_cells(a) != table_cells(b):
            fail("parity", f"{en} vs {de}: table line {n} has {table_cells(a)} cells vs "
                           f"{table_cells(b)}: {a.strip()[:60]!r}")


def heading_tokens(heading):
    """The language-neutral part of a heading: code spans and numbers with their letter prefix
    (3.01, L07, 5.1.2, WSL2 - also at the start of a German compound such as WSL2-Backend),
    sorted - the words around them are translated."""
    h = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", heading)
    spans = [m.group(2).strip() for m in re.finditer(r"(`+)(.+?)\1", h)]
    rest = re.sub(r"(`+).+?\1", " ", h)
    return sorted(spans + re.findall(r"[A-Za-z]*\d+(?:\.\d+)*", rest))


def check_heading_tokens(en, de, en_t, de_t):
    """md_structure compares heading levels only; a heading that names another exercise, control
    or command in DE than in EN keeps its level and was not caught."""
    def headings(t):
        out = []
        for line in md_scan(t)[0]:
            m = re.match(r"^#{1,6}\s+(.*?)\s*#*\s*$", line)
            if m:
                out.append(m.group(1))
        return out
    for n, (a, b) in enumerate(zip(headings(en_t), headings(de_t)), 1):
        if heading_tokens(a) != heading_tokens(b):
            fail("parity", f"{en} vs {de}: heading {n} {a!r}: code spans / numbers differ: "
                           f"{heading_tokens(a)} vs {heading_tokens(b)}")


def check_code_parity(en, de, en_blocks, de_blocks):
    """Code blocks with an info string (bash, yaml, ...) must hold the same code in EN and DE;
    comments may be translated. Blocks without an info string (diagrams, trees, placeholders)
    are translated freely. A deliberate difference needs PARITY_MARKER on the line before the
    block (in either file)."""
    for n, ((info, a, ma), (_, b, mb)) in enumerate(zip(en_blocks, de_blocks), 1):
        if not info or ma or mb:
            continue
        ca, cb = code_without_comments(a), code_without_comments(b)
        if ca != cb:
            diff = next((i for i, (x, y) in enumerate(zip(ca, cb)) if x != y), min(len(ca), len(cb)))
            got = (ca[diff] if diff < len(ca) else "<end>", cb[diff] if diff < len(cb) else "<end>")
            fail("parity", f"{en} vs {de}: code block {n} ({info}) differs outside comments: "
                           f"{got[0]!r} vs {got[1]!r} - fix the code or mark the DE block with "
                           f"{PARITY_MARKER}")


def short(v):
    if isinstance(v, list) and len(v) > 12:
        return f"[{len(v)} items] {v[:12]}..."
    return v


def gh_slug(heading):
    """GitHub-style anchor for a heading."""
    s = re.sub(r"[*`]|(?<!\w)_+|_+(?!\w)|\[([^\]]*)\]\([^)]*\)", r"\1", heading.strip()).lower()
    s = "".join(ch for ch in s if ch in " -_" or unicodedata.category(ch)[0] in "LN")
    return s.replace(" ", "-")


def anchor_order(path, cache={}):
    """The anchors of a Markdown file in heading order (GitHub style, -1/-2 for repeats)."""
    if path not in cache:
        seen = collections.Counter()
        out = []
        prose, _ = md_scan(read(path))
        for line in prose:
            m = re.match(r"^#{1,6}\s+(.*?)\s*#*\s*$", line)
            if m:
                slug = gh_slug(m.group(1))
                out.append(slug if not seen[slug] else f"{slug}-{seen[slug]}")
                seen[slug] += 1
        cache[path] = out
    return cache[path]


def anchors(path):
    return set(anchor_order(path))


SWITCH_LINE_RE = re.compile(r"^\*\[(Deutsch|English)\]\([^)]*\)\*\s*$")


def check_links(files):
    for f in (f for f in files if f.endswith(".md")):
        src = os.path.join(ROOT, f)
        text = read(src)
        check_twin_links(f, src, text)
        for target in md_links(text):
            if re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I):
                continue  # http(s), mailto, ...
            path, _, frag = target.partition("#")
            path = path.split("?")[0]
            if path.startswith("/"):
                fail("links", f"{f}: absolute link '{target}' - use a path relative to the file")
                continue
            dest = os.path.normpath(os.path.join(os.path.dirname(src), path)) if path else src
            if not os.path.exists(dest):
                fail("links", f"{f}: broken link '{target}'")
            elif frag and dest.endswith(".md") and frag not in anchors(dest):
                fail("links", f"{f}: anchor '#{frag}' not found in {rel(dest)}")


def check_twin_links(f, src, text):
    """A DE file links the DE twin of a page where one exists, an EN file the EN page; only the
    language switch line links the other language."""
    de = f.endswith(".de.md")
    prose, _ = md_scan(text)
    for line in prose:
        if SWITCH_LINE_RE.match(line.strip()):
            continue
        for target in md_links(line):
            path = target.partition("#")[0].split("?")[0]
            if not path.endswith(".md") or re.match(r"^[a-z][a-z0-9+.-]*:", path, re.I):
                continue
            dest = os.path.normpath(os.path.join(os.path.dirname(src), path))
            if de and not path.endswith(".de.md") and os.path.isfile(dest[:-3] + ".de.md"):
                fail("links", f"{f}: '{target}' links the English page - use its German twin "
                              f"{os.path.basename(path)[:-3]}.de.md")
            elif not de and path.endswith(".de.md"):
                fail("links", f"{f}: '{target}' links a German page from an English one")


# --------------------------------------------------------------------------- controls

CONTROL_KEYS = ["id", "section", "title", "level", "container", "exercises", "platforms"]
CIS_ID_RE = re.compile(r"^\d+(?:\.\d+)*$")


def check_controls(exs):
    path = os.path.join(ROOT, "cis-catalogue", "controls.yml")
    try:
        data = load_yaml(path)
    except (OSError, yaml.YAMLError) as exc:
        fail("controls", f"cis-catalogue/controls.yml: {exc}")
        return
    if not (isinstance(data, dict) and list(data) == ["controls"] and isinstance(data["controls"], list)):
        fail("controls", "cis-catalogue/controls.yml: top level must be exactly 'controls: [...]'")
        return
    meta = {m["id"]: m for _, m in exs if meta_keys_ok(m)}
    known = {m.get("id") for _, m in exs}  # includes exercises whose meta.yml is invalid
    controls = {}
    for c in data["controls"]:
        cid = c.get("id") if isinstance(c, dict) else None
        where = f"cis-catalogue/controls.yml: control {cid!r}"
        if not isinstance(c, dict) or list(c) != CONTROL_KEYS:
            fail("controls", f"{where}: keys must be {CONTROL_KEYS}")
            continue
        if not (isinstance(cid, str) and CIS_ID_RE.match(cid)):
            fail("controls", f"{where}: id must be a quoted dotted number")
            continue
        if cid in controls:
            fail("controls", f"{where}: duplicate id")
        controls[cid] = c
        if c["level"] not in (1, 2):
            fail("controls", f"{where}: level must be 1 or 2")
        if c["container"] not in ("full", "config", "no"):
            fail("controls", f"{where}: container must be full, config or \"no\"")
        if not all(is_str(c[k]) for k in ("section", "title", "platforms")):
            fail("controls", f"{where}: section, title, platforms must be non-empty strings")
        ex = c["exercises"]
        if not (isinstance(ex, list) and all(isinstance(x, str) for x in ex)):
            fail("controls", f"{where}: exercises must be a list of quoted ids")
            continue
        if ex != sorted(set(ex)):
            fail("controls", f"{where}: exercises must be sorted and unique")
        for x in ex:
            if x not in known:
                fail("controls", f"{where}: exercise {x} does not exist")
    ids = list(controls)
    if ids != sorted(ids, key=lambda i: [int(p) for p in i.split(".")]):
        fail("controls", "cis-catalogue/controls.yml: controls are not sorted by id")
    # Every CIS id named in an exercise's meta cis.section must be a control that lists the
    # exercise, and the exercise level must cover the control level. Free text like
    # "Sections 1-7" or "(operations)" is not an id and is skipped; deeper ids than the
    # catalogue (e.g. 5.3.3.1) are reported only if they are not catalogue entries either.
    for mid, m in sorted(meta.items()):
        for part in m["cis"]["section"].split("/"):
            tok = part.split()[0] if part.split() else ""
            if not CIS_ID_RE.match(tok):
                continue
            c = controls.get(tok)
            if c is None:
                if not any(tok.startswith(k + ".") for k in controls):
                    fail("controls", f"exercise {mid}: CIS id {tok} (meta cis.section) is not in "
                                     "cis-catalogue/controls.yml")
                continue
            if mid not in c["exercises"]:
                fail("controls", f"exercise {mid}: names CIS {tok} in meta.yml, but control {tok} "
                                 f"does not list it in exercises")
            if f"L{c['level']}" not in m["cis"]["level"]:
                fail("controls", f"exercise {mid}: level '{m['cis']['level']}' does not include "
                                 f"L{c['level']} of control {tok}")


# --------------------------------------------------------------------------- lessons

LESSON_DIR = "docs/lessons"
LESSON_NAME_RE = re.compile(r"^L(\d\d)-[a-z0-9]+(?:-[a-z0-9]+)*$")
LESSON_TEMPLATE = "TEMPLATE"
LESSON_SECTIONS = {
    "en": ["Learning goals", "Theory", "CIS background", "Platform differences", "Pitfalls",
           "Exercises", "Self-check", "Further reading"],
    "de": ["Lernziele", "Theorie", "CIS-Hintergrund", "Plattformunterschiede", "Stolperfallen",
           "Übungen", "Selbstkontrolle", "Weiterführendes"],
}
LESSON_HEAD = {"en": ["Exercises", "CIS sections", "Reading time", "Builds on"],
               "de": ["Übungen", "CIS-Abschnitte", "Lesezeit", "Baut auf"]}
LESSON_TIME_RE = {"en": re.compile(r"^~([1-9]\d*) min$"), "de": re.compile(r"^~([1-9]\d*) Min\.$")}
LESSON_SWITCH = {"en": "*[Deutsch]({}.de.md)*", "de": "*[English]({}.md)*"}
LESSON_ANSWER = {"en": "Answer", "de": "Antwort"}
LESSON_ID_RE = re.compile(r"^L\d\d$")


def control_ids():
    try:
        data = load_yaml(os.path.join(ROOT, "cis-catalogue", "controls.yml"))
        return {c["id"] for c in data["controls"] if isinstance(c, dict) and "id" in c}
    except (OSError, yaml.YAMLError, KeyError, TypeError):
        return set()  # reported by the controls check


def lesson_list(where, label, cell, pattern, known, key):
    """'-' or a comma-separated, sorted, unique list of known ids -> list (None on error)."""
    if cell == "-":
        return []
    items = [x.strip() for x in cell.split(",")]
    bad = [x for x in items if not pattern.match(x)]
    if bad:
        fail("lessons", f"{where}: {label}: malformed {bad} - use '-' or e.g. "
                        f"{'3.01, 3.02' if pattern is ID_RE else '5.1, 5.2' if pattern is CIS_ID_RE else 'L00, L01'}")
        return None
    if items != sorted(set(items), key=key):
        fail("lessons", f"{where}: {label}: must be sorted and unique: {cell}")
    unknown = [x for x in items if x not in known]
    if unknown:
        fail("lessons", f"{where}: {label}: unknown {unknown}")
    return items


def lesson_sections(prose):
    """{H2 title: [prose lines]} plus the ordered list of H2 titles."""
    order, body, cur = [], {}, None
    for line in prose:
        m = re.match(r"^##\s+(.*?)\s*#*\s*$", line)
        if m and not line.startswith("###"):
            cur = m.group(1)
            order.append(cur)
            body[cur] = []
        elif cur is not None:
            body[cur].append(line)
    return order, body


def check_lesson(f, ex_dirs, controls, lessons):
    """One lesson file; returns its header cells (or None) for the EN/DE comparison.

    ex_dirs maps exercise id -> exercise directory (repo-relative)."""
    lang = "de" if f.endswith(".de.md") else "en"
    stem = os.path.basename(f)[:-6 if lang == "de" else -3]
    template = stem == LESSON_TEMPLATE
    m = LESSON_NAME_RE.match(stem)
    if not (template or m):
        fail("lessons", f"{f}: file name must be LNN-slug.md / LNN-slug.de.md (or {LESSON_TEMPLATE}.md)")
        return None
    num = "NN" if template else m.group(1)
    prose, _ = md_scan(read(os.path.join(ROOT, f)))
    lines = [l for l in prose if l.strip()]
    if not lines or not re.match(rf"^# L{num} - \S", lines[0]):
        fail("lessons", f"{f}: first line must be '# L{num} - <title>'")
        return None
    if len(lines) < 2 or lines[1].strip() != LESSON_SWITCH[lang].format(stem):
        fail("lessons", f"{f}: second line must be {LESSON_SWITCH[lang].format(stem)}")
        return None
    head = table_rows("\n".join(lines[2:5]))
    if not (len(lines) > 5 and len(head) == 2 and re.fullmatch(r"\|[\s:|-]+\|", lines[3].strip())
            and not lines[5].lstrip().startswith("|")):
        fail("lessons", f"{f}: the language switch must be followed by the header table "
                        f"(header row, separator, exactly one data row)")
        return None
    if head[0] != LESSON_HEAD[lang]:
        fail("lessons", f"{f}: header table columns must be {LESSON_HEAD[lang]}, not {head[0]}")
        return None
    cells = head[1]
    if len(cells) != 4:
        fail("lessons", f"{f}: header table data row needs 4 cells")
        return None
    order, body = lesson_sections(prose)
    if order != LESSON_SECTIONS[lang]:
        fail("lessons", f"{f}: '##' sections must be exactly {LESSON_SECTIONS[lang]}, found {order}")
    # self-check: numbered questions, each with one folded answer
    sc = body.get(LESSON_SECTIONS[lang][6], [])
    questions = [l for l in sc if re.match(r"^\d+[.)]\s", l)]
    opened = [l for l in sc if "<details>" in l]
    closed = [l for l in sc if "</details>" in l]
    summaries = re.findall(r"<summary>(.*?)</summary>", "\n".join(sc))
    if not questions:
        fail("lessons", f"{f}: {LESSON_SECTIONS[lang][6]}: no numbered questions")
    if not (len(questions) == len(opened) == len(closed) == len(summaries)):
        fail("lessons", f"{f}: {LESSON_SECTIONS[lang][6]}: {len(questions)} questions, "
                        f"{len(opened)} <details>, {len(closed)} </details>, {len(summaries)} "
                        f"<summary> - every question needs exactly one folded answer")
    outside = [l for l in prose if re.search(r"</?details>", l) and l not in sc]
    if outside:
        fail("lessons", f"{f}: <details> outside {LESSON_SECTIONS[lang][6]} (also in comments): "
                        f"'lab lesson' hides everything between <details> and </details>")
    wrong = [s for s in summaries if s.strip() != LESSON_ANSWER[lang]]
    if wrong:
        fail("lessons", f"{f}: {LESSON_SECTIONS[lang][6]}: summary must be '{LESSON_ANSWER[lang]}', "
                        f"not {wrong}")
    if template:
        return None  # placeholder values
    where = f"{f}: header table"
    ex = lesson_list(where, LESSON_HEAD[lang][0], cells[0], ID_RE, set(ex_dirs), id_key)
    lesson_list(where, LESSON_HEAD[lang][1], cells[1], CIS_ID_RE, controls, id_key)
    if not LESSON_TIME_RE[lang].match(cells[2]):
        fail("lessons", f"{where}: {LESSON_HEAD[lang][2]} must look like "
                        f"{'~20 min' if lang == 'en' else '~20 Min.'}, not '{cells[2]}'")
    deps = lesson_list(where, LESSON_HEAD[lang][3], cells[3], LESSON_ID_RE, lessons, lambda x: x)
    later = [d for d in deps or [] if d >= f"L{num}"]
    if later:
        fail("lessons", f"{where}: {LESSON_HEAD[lang][3]}: {later} - only earlier lessons")
    # the exercises table lists exactly the header's exercises, in the same order
    if ex is not None:
        rows = table_rows("\n".join(body.get(LESSON_SECTIONS[lang][5], [])))
        listed = []
        readme = "README.de.md" if lang == "de" else "README.md"
        for row in rows[1:]:
            lm = re.match(r"^\[([^\]]+)\]\(([^)\s]*)\)", row[0])
            listed.append(lm.group(1) if lm else row[0])
            # each row links to the README of exactly the exercise named in its link text
            eid = lm.group(1) if lm else row[0]
            if eid not in ex_dirs:
                continue  # unknown ids are reported by the header comparison below
            want = os.path.relpath(f"{ex_dirs[eid]}/{readme}", LESSON_DIR).replace(os.sep, "/")
            got = lm.group(2) if lm else None
            if got is None or posixpath.normpath(posixpath.join(LESSON_DIR, got)) != \
                    posixpath.normpath(posixpath.join(LESSON_DIR, want)):
                fail("lessons", f"{f}: {LESSON_SECTIONS[lang][5]}: {eid} must link to {want}"
                                + (f", not {got}" if got else " (no link)"))
        if listed != ex:
            fail("lessons", f"{f}: {LESSON_SECTIONS[lang][5]}: table lists {listed}, header table "
                            f"says {ex}")
    return cells


def lesson_headers(lang):
    """[(LNN, stem, title line, header cells)] of the tracked lesson files, sorted; lenient -
    a malformed file is skipped here and reported by the lessons check."""
    out = []
    d = os.path.join(ROOT, LESSON_DIR)
    suffix = ".de.md" if lang == "de" else ".md"
    names = sorted(posixpath.basename(f) for f in tracked_files()
                   if posixpath.dirname(f) == LESSON_DIR)
    for name in names:
        stem = name[:-len(suffix)]
        if not name.endswith(suffix) or (lang == "en" and name.endswith(".de.md")) \
                or not LESSON_NAME_RE.match(stem):
            continue
        prose, _ = md_scan(read(os.path.join(d, name)))
        lines = [l for l in prose if l.strip()]
        head = table_rows("\n".join(lines[2:5])) if len(lines) > 4 else []
        if lines and len(head) == 2 and len(head[1]) == 4:
            out.append((stem[:3], stem, lines[0][2:].strip(), head[1]))
    return out


LP_HEAD = {"en": ["Lesson", "Prepares", "Reading time"], "de": ["Lektion", "Bereitet vor", "Lesezeit"]}


def check_learning_path():
    """docs/LEARNING_PATH(.de).md: the lesson table holds one row per lesson, in order, built from
    the lesson header (link text = title line, exercises, reading time)."""
    for lang, f in (("en", "docs/LEARNING_PATH.md"), ("de", "docs/LEARNING_PATH.de.md")):
        p = os.path.join(ROOT, f)
        if not os.path.isfile(p):
            fail("lessons", f"{f} missing")
            continue
        rows, table = [], None
        for line in read(p).splitlines():
            s = line.strip()
            if not (s.startswith("|") and s.endswith("|")):
                table = None
                continue
            cells = [c.strip() for c in s[1:-1].split("|")]
            if table is None:
                table = cells
            elif table == LP_HEAD[lang] and not re.fullmatch(r"\|[\s:|-]+\|", s):
                rows.append(cells)
        suffix = ".de.md" if lang == "de" else ".md"
        want = [[f"[{title}](lessons/{stem}{suffix})", cells[0], cells[2]]
                for _, stem, title, cells in lesson_headers(lang)]
        if not rows:
            fail("lessons", f"{f}: no lesson table with the columns {LP_HEAD[lang]}")
        elif rows != want:
            diff = [r for r in rows if r not in want] + [w for w in want if w not in rows]
            fail("lessons", f"{f}: the lesson table must list every lesson in order as "
                            f"| [title line](lessons/LNN-slug{suffix}) | exercises | reading time | "
                            f"of its header; rows that differ: {diff or 'none - wrong order or duplicates'}")


def check_lessons(files, exs):
    # The gate reads tracked files only: a new lesson that was not `git add`ed is not checked.
    for f in untracked_files(LESSON_DIR):
        if f.endswith(".md"):
            warn("lessons", f"{f}: not tracked by git, so no check looked at it - git add it")
    paths = [f for f in files if f.startswith(LESSON_DIR + "/") and f.endswith(".md")]
    nested = [f for f in paths if f.count("/") != LESSON_DIR.count("/") + 1]
    for f in nested:
        fail("lessons", f"{f}: lessons live directly in {LESSON_DIR}/")
    paths = [f for f in paths if f not in nested]
    lessons = {}
    for f in paths:
        m = LESSON_NAME_RE.match(os.path.basename(f).split(".")[0])
        if m and not f.endswith(".de.md"):
            lid = f"L{m.group(1)}"
            if lid in lessons:
                fail("lessons", f"{f}: lesson number {lid} also used by {lessons[lid]}")
            lessons[lid] = f
    if paths and f"{LESSON_DIR}/{LESSON_TEMPLATE}.md" not in paths:
        fail("lessons", f"{LESSON_DIR}/{LESSON_TEMPLATE}.md missing")
    ex_dirs = {m.get("id"): rel(d) for d, m in exs}
    controls = control_ids()
    heads = {}
    for f in sorted(paths):
        heads[f] = check_lesson(f, ex_dirs, controls, lessons)
    for f, en in heads.items():
        de = heads.get(f[:-3] + ".de.md") if not f.endswith(".de.md") else None
        if en is None or de is None:
            continue
        tn, td = LESSON_TIME_RE["en"].match(en[2]), LESSON_TIME_RE["de"].match(de[2])
        if (en[0], en[1], en[3]) != (de[0], de[1], de[3]) or (tn and td and tn.group(1) != td.group(1)):
            fail("lessons", f"{f} vs {f[:-3]}.de.md: header table values differ: {en} vs {de}")
    if lessons:
        check_learning_path()


# --------------------------------------------------------------------------- main

CHECKS = ("meta", "parity", "links", "controls", "lessons")


def main(argv):
    wanted = argv or list(CHECKS)
    unknown = [a for a in wanted if a not in CHECKS]
    if unknown:
        print(f"unknown check(s): {unknown}; choose from {list(CHECKS)}", file=sys.stderr)
        return 2
    files = tracked_files()
    if "meta" not in wanted:
        quiet.add("meta")
    exs = check_meta() if {"meta", "controls", "lessons"} & set(wanted) else []
    if "parity" in wanted:
        check_parity(files)
    if "links" in wanted:
        check_links(files)
    if "controls" in wanted:
        check_controls(exs)
    if "lessons" in wanted:
        check_lessons(files, exs)
    for c in wanted if len(wanted) > 1 else []:
        print(f"{'FAIL' if failures[c] else 'ok  '} {c}" + (f" ({failures[c]})" if failures[c] else ""))
    return 1 if any(failures[c] for c in wanted) else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
