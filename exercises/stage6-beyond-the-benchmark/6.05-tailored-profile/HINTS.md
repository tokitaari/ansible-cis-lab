# 6.05 - Tailoring: your own profile with documented deviations

## Hint 1

Start with the tailoring file alone. L22 shows one that `autotailor` wrote: generate one for debian, read it, and then write a template that produces the same structure from `deviations`, with the reasons added. Test it by hand with `oscap xccdf eval --tailoring-file ... --profile ...` before you change the play. The profile you pass to `--profile` is now yours, not the one it extends.

## Hint 2

- Order inside `Profile`: `title`, then the `select` elements, then the `refine-value` elements.
- `select` takes `selected="true"` or `"false"` in lower case. YAML's `true` comes out of Jinja as `True`: use `| lower`.
- A value can be changed with `set-value` (the value as text) or with `refine-value` (one of the variants the content offers, chosen by `selector`). Only `refine-value` can hold a `<remark>`. The umask has the selectors `007`, `022`, `027` and `077`; write `"077"` in quotes in YAML.
- Reasons are free text: `| e` protects the XML from `&` and `<`.
- `oscap` does not fail on an unknown rule. It writes `... does not exist in Benchmark and it will be ignored` to stderr and goes on. Extend `failed_when` of the scan with `scan_run.stderr`.
- An unknown value gives no message at all. The results file shows it: every value of the content is there as `<set-value idref="...">`, an unknown one is not. Look for each value of `deviations` after the scan.
- `oscap xccdf generate fix --fix-type ansible` reads either a data stream (fixes for the whole profile) or a results file (`--result-id ""`, fixes for the failed rules). It needs the tailoring file in both cases.
- The tailoring file must lie on the control node *and* on the host: a `template` task with `delegate_to: localhost`, then `copy`.

## Hint 3

Skeletons - fill in every `...`. In `site.yml` add `vars_files: [deviations.yml]` and, around the scan of 6.04: template, copy, two more arguments for the scan, the stricter `failed_when`, a task that looks for every value in the results, `generate fix`, and one more file to fetch.

```yaml
---
# deviations.yml
deviations:
  - rule: use_pam_wheel_group_for_su
    selected: "..."
    reason: "..."
  # the other two deviations: one rule, one value (value, selector, reason)
```

```
{# templates/tailoring.xml.j2 #}
<?xml version="1.0" encoding="UTF-8"?>
<xccdf:Tailoring xmlns:xccdf="http://checklists.nist.gov/xccdf/1.2" id="xccdf_lab.example_tailoring_cis-l1">
  <xccdf:version time="2027-01-01T00:00:00">1</xccdf:version>
  <xccdf:Profile id="..." extends="...">
    <xccdf:title override="true">...</xccdf:title>
{% for d in deviations if d.rule is defined %}
    <xccdf:select idref="..." selected="...">
      <xccdf:remark>...</xccdf:remark>
    </xccdf:select>
{% endfor %}
    ...
  </xccdf:Profile>
</xccdf:Tailoring>
```

Reference: `lab solution 6.05`.
