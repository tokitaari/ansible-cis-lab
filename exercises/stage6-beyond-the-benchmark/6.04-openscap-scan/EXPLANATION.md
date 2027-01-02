# 6.04 - OpenSCAP: scan four hosts and judge the results: Explanation

### What the check verifies
`lab check 6.04` runs `check.sh`; then `lab` runs your `site.yml` once more with `--check` and
expects `changed=0` (`idempotency: true`).

1. **A scan that cannot run:** `site.yml --limit debian -e scan_profile=no_such_profile` must fail.
   `oscap` ends with exit code 1 there.
2. **Your `site.yml`** on all four hosts must succeed, although rules fail.
3. **The files:** `reports/<host>-results.xml` and `reports/<host>.html` exist and were written by
   this run; the results hold a `TestResult` of the profile from the README. On debian, ubuntu and
   fedora the benchmark must be the one of the host, so swapped data streams are found.
4. **The summary:** the check counts the `rule-result` elements of the fetched results itself and
   compares `profile`, `counts`, `evaluated` and `verdict` for every host. No expected number is
   written into the check, so newer content or a hardened host does not break it.

Not checked: the file modes on the hosts, and whether the host differences are data.

### How it works

#### Three exit codes
`oscap xccdf eval` ends with 0 when no rule ended with `fail`, `error` or `unknown`, with 2 when at
least one did, and with 1 when the scan could not run: unknown profile, unreadable data stream. So 2
can also mean that a test broke; only the counts tell. `command` calls everything but 0 a failure, so
the play stops on the first host with a 2. The opposite
mistake is worse: `failed_when: false` also swallows the 1, and the results on the host are those
of the last scan that worked. `failed_when: scan_run.rc not in [0, 2]` separates the two.

#### Green and empty: rocky
Rocky ends with exit code 0 and `notapplicable` for every rule. Nothing failed, because nothing was
checked. A data stream names the operating systems it was written for (the benchmark's `platform`
elements), and `oscap` evaluates no rule when none of them matches the host.

That this alone is enough was measured with the upstream RHEL 10 content on plain Rocky 10 and Alma
10 containers: all 325 rules `notapplicable`. With the one `platform` line of the benchmark removed
from a copy, 81 rules were evaluated on Rocky and 76 on Alma, in the same containers. The packaged
`ssg-rl10-ds.xml` (0.1.82) shows the same picture on the rocky target; there the cause was not
traced. Do not edit the platform line in production: you would turn off the one check that the
content fits the host. Use content made for the distribution.

The verdict `no-result` exists for this case. A pipeline that looks at the exit code only, or counts
the failed rules, reports rocky as the best host of the fleet.

#### Why most rules are `notapplicable` on the other three
Rules, and groups of rules, carry platform conditions of their own. In the Debian 13 profile 228 of
427 rules need an installed kernel package (`linux-base` on Debian and Ubuntu, `kernel-core` on
Fedora), 7 need a real machine (no `/.dockerenv`), others need a package such as `gdm3`. The
containers have no kernel package, so every SSH, sysctl and audit rule drops out. What is left are
file permissions, accounts and packages. On a VM the same play evaluates far more.

#### Two ways to get content
Fedora and Rocky ship the content as `scap-security-guide`; it is updated with the system and its
version is not yours to choose. For Debian 13 and Ubuntu 26.04 the lab builds it in the control node
from a pinned commit (`/opt/cac/REVISION`) and the play pushes it. Then every host gets the same
state, and you are the one who has to update it. Lesson L22 shows how it is built.

### Per-family notes

| os_family | Hosts | What the scan meets |
|---|---|---|
| Debian | debian, ubuntu | no package index in the image; content from the control node; profile `cis_level1_server`. The Ubuntu 26.04 profile is still marked as a draft |
| RedHat | fedora | content from the package; the profile is called `cis_server_l1` and is marked as a draft |
| RedHat | rocky | content from the package, no rule evaluated |

Measured in containers (plain distribution images for debian, fedora and rocky, the lab image for
ubuntu): debian 160 of 427 rules evaluated, 5 failed; ubuntu 169 of 442, 25 failed; fedora 83 of
324, 8 failed; rocky 0 of 324. Your numbers differ with the state of the targets.

### Pitfalls and measured facts

| Symptom | Cause | Fix |
|---|---|---|
| The play fails on the first host with exit code 2 | `command` accepts 0 only | `failed_when: scan_run.rc not in [0, 2]` |
| `counts` is `{"Result": 427}` or empty | `stdout_lines` splits at the carriage return that `oscap` writes after `Result` | search `stdout` with `^Result\s+(\w+)` and `multiline=True` |
| `No package matching 'openscap-scanner' is available` on ubuntu | the image has no package index, and its directory looks fresh to `cache_valid_time` | look for the index files first, as in 3.03 |
| `No profile matching suffix "..." was found`, exit code 1 | the profile is called differently in this data stream | `oscap info --profiles <data stream>` |
| A second run reports `changed` | `fetch` sees new time stamps in the results every time | `changed_when: false` |
| `WARNING: Datastream component ... points out to the remote` | the data stream links to a vulnerability feed that is not downloaded | harmless here; `--fetch-remote-resources` would load it |
| rocky is the only host with the verdict `pass` | 0 failed of 0 evaluated | `no-result` when nothing was evaluated |

### Real-world notes
- Report the number of evaluated rules next to the failed ones, always. It is the number that tells
  you that a platform, a package or a new release silently took rules away.
- Results and reports describe how to attack the host. Keep them readable for root only, fetch them
  over the connection you already have, and decide how long you store them.
- A scan is cheap, but not free: some rules search the whole file system. Scan in batches (L14) and
  not at the same minute on every host.
- Pin the content version in the report. A rule that changed from `pass` to `fail` may be a changed
  host or a changed rule.
- The profile is an interpretation of the benchmark by the ComplianceAsCode project. An auditor who
  asks for CIS-CAT results wants those.

### Further reading
- Lesson [L21 - Scanning with OpenSCAP](../../../docs/lessons/L21-scanning-with-openscap.md): data streams, result states, applicability, reports - the concepts before this exercise.
- Lesson [L10 - Compliance reporting](../../../docs/lessons/L10-compliance-reporting.md): findings as data, and why `not-applicable` needs a reason.
- Exercise [6.05 - Tailoring](../6.05-tailored-profile/README.md): the same scan with a profile of your own.
- [OpenSCAP user manual](https://github.com/OpenSCAP/openscap/blob/main/docs/manual/manual.adoc) - `oscap xccdf eval`, results, reports.

## Reference solution

Show it with `lab solution 6.04`, apply it with `lab solve 6.04` (it writes `reports/` and
`summary.json` to `/lab/work/6.04/`).
