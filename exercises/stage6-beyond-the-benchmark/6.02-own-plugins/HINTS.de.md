# 6.02 - Eigene Plugins: ein Filter und ein Callback für den Compliance-Report

## Hinweis 1

Sieh dir zuerst die Daten an: Führe das Starter-`site.yml` aus und lies `cat /lab/ansible/roles/cis_probe/tasks/main.yml` - jeder Befund ist ein Dict mit einem `status`. Baue dann ein Stück nach dem anderen. Eine Filter-Datei braucht eine Klasse `FilterModule` mit einer Methode `filters()`, die `{"cis_counts": <Funktion>, ...}` liefert; teste die Funktion aus Python, bevor du sie in `site.yml` verwendest. Ein Callback ist eine Klasse `CallbackModule`, abgeleitet von `CallbackBase`; ihre Methode `v2_playbook_on_stats(self, stats)` läuft einmal nach dem Recap. Lektion L19 zeigt beides mit anderen Beispielen, und wie du einen Callback aktivierst.

## Hinweis 2

- `cis_counts`: Fang mit `dict.fromkeys(<die sechs Status>, 0)` an und zähle je Befund 1 dazu; ein Status, der kein Schlüssel ist, ist der Fehlerfall. Wirf `AnsibleFilterError` (`from ansible.errors import AnsibleFilterError`) und setze den Status in die Meldung.
- `cis_score`: Bau auf `cis_counts` auf, dann wirft der unbekannte Status auch dort. "Abgerundet" ist `//` auf ganzen Zahlen; Pythons `round()` macht aus 66,7 eine 67, der Vertrag will 66.
- Prüfe mit `isinstance()`, nie mit `type(x) is list`: Ein Play übergibt dem Filter Lazy-Container.
- `set_stats`: `data: {cis_compliance: {counts: ..., score: ...}}`, `per_host: true`. Der Default `aggregate: true` würde die Zahlen zweier Aufrufe addieren; eine Probe je Host und Lauf soll ersetzen.
- Im Callback: `stats.processed` (jeder Host des Laufs), `stats.failures`, `stats.dark` (unerreichbar), `stats.custom[<host>]` (die `set_stats`-Daten). Ein Host, der vor `set_stats` gescheitert ist, hat keinen Eintrag in `stats.custom`.
- Die Option braucht einen `DOCUMENTATION`-String; `self.get_option("report_path")` liest sie. Prüfe mit `ansible-doc -t callback -M callback_plugins cis_report`.
- Eine Ausnahme im Callback ergibt nur `[WARNING]: Callback dispatch ... failed` und Exit-Code 0: Suche nach jedem Lauf nach dieser Zeile.

## Hinweis 3

Gerüste - fülle jedes `"..."`. Ersetze in `site.yml` den Debug-Task des Starters durch einen `set_stats`-Task, der beide Filter verwendet.

```python
# filter_plugins/cis_filters.py
from ansible.errors import AnsibleFilterError

STATUSES = ("...",)                  # die sechs Status aus R1


def cis_counts(findings):
    counts = dict.fromkeys(STATUSES, 0)
    for finding in findings:
        ...                          # unbekannter Status -> AnsibleFilterError, der ihn nennt
    return counts


def cis_score(findings):
    counts = cis_counts(findings)
    assessed = "..."                 # pass + fixed + fail
    ...                              # None, wenn nichts bewertet wurde, sonst abgerundet


class FilterModule:
    def filters(self):
        return {"...": cis_counts, "...": cis_score}
```

```python
# callback_plugins/cis_report.py
import json

from ansible.plugins.callback import CallbackBase

DOCUMENTATION = r"""
name: cis_report
type: aggregate
short_description: "..."
description: "..."
options:
  report_path:
    description: "..."
    default: "..."
    env:
      - name: "..."
"""


class CallbackModule(CallbackBase):
    CALLBACK_VERSION = 2.0
    CALLBACK_TYPE = "..."
    CALLBACK_NAME = "..."
    CALLBACK_NEEDS_ENABLED = "..."

    def v2_playbook_on_stats(self, stats):
        report = {}
        for host in sorted(stats.processed):
            ...                      # unreachable, failed, no-data oder ok (R3)
        ...                          # json.dump nach self.get_option("report_path")
        ...                          # eine Zeile je Host (R4): self._display.display(...)
```

Musterlösung: `lab solution 6.02`.
