# 6.05 - Tailoring: ein eigenes Profil mit dokumentierten Abweichungen

## Hinweis 1

Beginne mit der Tailoring-Datei allein. L22 zeigt eine, die `autotailor` geschrieben hat: Erzeuge eine für debian, lies sie, und schreib dann ein Template, das aus `deviations` denselben Aufbau erzeugt, ergänzt um die Begründungen. Teste sie von Hand mit `oscap xccdf eval --tailoring-file ... --profile ...`, bevor du das Play änderst. Das Profil hinter `--profile` ist jetzt deines, nicht das, das es erweitert.

## Hinweis 2

- Reihenfolge in `Profile`: `title`, dann die `select`-Elemente, dann die `refine-value`-Elemente.
- `select` nimmt `selected="true"` oder `"false"` in Kleinbuchstaben. Das `true` aus YAML kommt aus Jinja als `True` heraus: nimm `| lower`.
- Einen Wert änderst du mit `set-value` (der Wert als Text) oder mit `refine-value` (eine der Varianten, die die Inhalte anbieten, gewählt über `selector`). Nur `refine-value` kann ein `<remark>` enthalten. Die umask hat die Selektoren `007`, `022`, `027` und `077`; schreib `"077"` in YAML in Anführungszeichen.
- Begründungen sind freier Text: `| e` schützt das XML vor `&` und `<`.
- `oscap` scheitert nicht an einer unbekannten Regel. Es schreibt `... does not exist in Benchmark and it will be ignored` nach stderr und macht weiter. Erweitere `failed_when` des Scans um `scan_run.stderr`.
- Zu einem unbekannten Wert gibt es gar keine Meldung. Die Ergebnisdatei zeigt ihn: Jeder Wert der Inhalte steht dort als `<set-value idref="...">`, ein unbekannter nicht. Such nach dem Scan jeden Wert aus `deviations`.
- `oscap xccdf generate fix --fix-type ansible` liest entweder einen Data Stream (Korrekturen für das ganze Profil) oder eine Ergebnisdatei (`--result-id ""`, Korrekturen für die nicht bestandenen Regeln). Die Tailoring-Datei braucht es in beiden Fällen.
- Die Tailoring-Datei muss auf dem Control-Node *und* auf dem Host liegen: ein `template`-Task mit `delegate_to: localhost`, danach `copy`.

## Hinweis 3

Gerüste - fülle jedes `...` aus. In `site.yml` kommen `vars_files: [deviations.yml]` dazu und rund um den Scan aus 6.04: Template, Kopie, zwei weitere Argumente für den Scan, das strengere `failed_when`, ein Task, der jeden Wert in den Ergebnissen sucht, `generate fix` und eine weitere Datei zum Holen.

```yaml
---
# deviations.yml
deviations:
  - rule: use_pam_wheel_group_for_su
    selected: "..."
    reason: "..."
  # die anderen beiden Abweichungen: eine Regel, ein Wert (value, selector, reason)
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

Musterlösung: `lab solution 6.05`.
