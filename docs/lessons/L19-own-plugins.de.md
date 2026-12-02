# L19 - Eigene Plugins: Filter und Callbacks

*[English](L19-own-plugins.md)*

| Übungen | CIS-Abschnitte | Lesezeit | Baut auf |
|---|---|---|---|
| 6.02 | - | ~25 Min. | L04, L10 |

Der Compliance-Report von 5.01 zählt seine Befunde mit einer Jinja-Schleife über einen
`namespace` - das funktioniert, aber niemand kann es testen, und ein neuer Status bringt es
wortlos durcheinander. Außerdem schreibt ein Task den Report, und ein Host, der vor diesem Task
gescheitert ist, fehlt darin einfach. Diese Lektion verlegt beide Aufgaben nach Python: Ein
*Filter-Plugin* berechnet einen Wert aus Daten und lässt sich testen wie jede Funktion, ein
*Callback-Plugin* sieht den ganzen Lauf - jeden Host, auch die gescheiterten und die
unerreichbaren - und handelt an seinem Ende.

## Lernziele

Nach dieser Lektion kannst du ...

- [ ] Module von Plugins unterscheiden und sagen, wo Ansible nach einem Plugin sucht
- [ ] ein Filter-Plugin schreiben, es aus einem Play und aus reinem Python aufrufen und seine Fehler das Problem benennen lassen
- [ ] erklären, was ein Filter aus einem Play bekommt und warum `type(x) is list` dort falsch ist
- [ ] ein Callback-Plugin mit einer dokumentierten Option schreiben, es aktivieren und am Ende des Laufs dessen Statistik lesen
- [ ] Daten mit `set_stats` aus einem Play ans Ende des Laufs übergeben und vorhersagen, wie sich die Werte zweier Aufrufe verbinden
- [ ] einen kaputten Callback erkennen, obwohl der Lauf trotzdem mit Exit-Code 0 endet

## Theorie

### Plugins laufen auf dem Control-Node

Ein *Modul* wird auf ein Target kopiert und läuft dort; sein Ergebnis kommt als JSON zurück. Ein
*Plugin* läuft in Ansible selbst, auf dem Control-Node, und erweitert, was Ansible kann: Filter und
Tests in Jinja-Ausdrücken, Lookups, die Verbindung zu einem Host, das Inventar, die
Bildschirmausgabe. Jede Art ist ein *Plugin-Typ* mit einem eigenen Verzeichnisnamen:

| Typ | Verzeichnis | Verwendung |
|---|---|---|
| filter | `filter_plugins/` | in einem Jinja-Ausdruck, nach dem Pipe-Zeichen: `name(arg)` |
| test | `test_plugins/` | `{{ x is name }}` |
| lookup | `lookup_plugins/` | `lookup('name', ...)` |
| callback | `callback_plugins/` | reagiert auf Ereignisse des Laufs (Task gestartet, Host gescheitert, Lauf beendet) |

Ansible findet ein Plugin an vier Stellen, gemessen mit ansible-core 2.22:

- neben der **Playbook-Datei**: `filter_plugins/` im Verzeichnis von `site.yml` (ein Playbook,
  das von `/dev/stdin` gelesen wird, hat kein solches Verzeichnis);
- in einer **Rolle**, die das Play verwendet: `roles/<name>/filter_plugins/`, und auch die
  `callback_plugins/` einer Rolle;
- in den **konfigurierten Pfaden**: `[defaults] filter_plugins` / `callback_plugins` in
  `ansible.cfg`, oder `ANSIBLE_FILTER_PLUGINS` / `ANSIBLE_CALLBACK_PLUGINS`;
- in einer **Collection**, angesprochen über ihren FQCN (`community.general.dict_kv`).

Ein Plugin von einer der ersten drei Stellen hat keine Collection: Ansible führt es als
`ansible.legacy.<name>`. Für eine Rolle oder ein Projekt ist das in Ordnung; um Plugins zwischen
Projekten zu teilen, gehören sie in eine Collection.

### Ein Filter-Plugin

Ein Filter ist eine Python-Funktion. Ansible lädt jede `.py`-Datei eines Filter-Verzeichnisses,
sucht eine Klasse `FilterModule` und ruft ihre Methode `filters()` auf, die ein Dict von
Filternamen auf Funktionen liefert. Der Wert links vom `|` wird das erste Argument, die Werte in
den Klammern folgen:

```bash
mkdir -p /tmp/l19/filter_plugins && cd /tmp/l19
cat > filter_plugins/l19_filters.py <<'EOF'
"""Filter of lesson L19: one value out of a dict keyed by OS family."""
from ansible.errors import AnsibleFilterError


def by_family(data, family):
    """data[family], else data['default']; an error names what is missing."""
    if not isinstance(data, dict):
        raise AnsibleFilterError(f"by_family expects a dict, not {type(data).__name__}")
    if family in data:
        return data[family]
    if "default" in data:
        return data["default"]
    raise AnsibleFilterError(f"by_family: no entry for {family!r} and no 'default' (keys: {', '.join(sorted(data))})")


class FilterModule:
    def filters(self):
        return {"by_family": by_family}
EOF
cat > demo.yml <<'EOF'
---
- name: A value per OS family
  hosts: targets
  gather_facts: true
  gather_subset: [min]
  vars:
    ssh_service:
      Debian: ssh
      default: sshd
  tasks:
    - name: The SSH service of this host
      ansible.builtin.debug:
        msg: "{{ ssh_service | by_family(ansible_facts.os_family) }}"
EOF
ansible-playbook demo.yml
```

debian und ubuntu geben `ssh` aus, die anderen sechs `sshd`. Das ist der Zugriff je Familie aus
L04 - `ssh_service[ansible_facts.os_family] | default(ssh_service.default)` - mit einem
Unterschied: Fehlen sowohl die Familie als auch ein Default, liefert der Ausdruck irgendwo später
einen undefinierten Wert, der Filter dagegen hält sofort an und sagt, warum:

```bash
cd /tmp/l19 && ansible-playbook demo.yml -l debian,alpine -e '{"ssh_service": {"Debian": "ssh"}}'
```

alpine scheitert mit `The filter plugin 'by_family' failed: by_family: no entry for 'Alpine' and
no 'default' (keys: Debian)`, debian gibt weiter `ssh` aus. Wirf `AnsibleFilterError` für ein
Problem in den Daten; Ansible setzt jede Ausnahme eines Filters in dieselbe Zeile, darum hilft vor
allem die Meldung. Ein Filter, aus dem ein `KeyError` entkommt, meldet nur `failed: 'Alpine'`.

Ein Filter ist eine gewöhnliche Funktion, also lässt er sich ohne Ansible testen, aus Python oder
mit pytest:

```bash
cd /tmp/l19 && python3 -c 'import sys; sys.path.insert(0, "filter_plugins"); from l19_filters import by_family; print(by_family({"Debian": "ssh", "default": "sshd"}, "Alpine"))'
ansible-doc -t filter -l -M /tmp/l19/filter_plugins 2>/dev/null | grep by_family
```

Die erste Zeile gibt `sshd` aus. Die zweite zeigt, wie Ansible den Filter sieht:
`ansible.legacy.by_family UNDOCUMENTED`. Ein Filter in einem einfachen Verzeichnis lässt sich mit
einer YAML-Datei dokumentieren, die den Namen des Filters trägt und neben der `.py`-Datei liegt
(Schlüssel `DOCUMENTATION`, `EXAMPLES`, `RETURN`); `ansible-doc -t filter` zeigt ihn dann an.

### Daten aus einem Play: Lazy-Container und klare Fehler

Was ein Filter aus einem Play bekommt, ist nicht immer eine einfache `list` oder ein `dict`.
ansible-core ab 2.19 templatet verzögert: Eine Liste oder ein Dict aus den Variablen kommt als
`_AnsibleLazyTemplateList` oder `_AnsibleLazyTemplateDict` an, die ihre Einträge erst beim Lesen
templaten. Diese Klassen sind von `list` und `dict` abgeleitet, also ist `isinstance(data, dict)`
wahr, und `for`, `in`, `len()` und `.get()` funktionieren wie gewohnt - aber `type(data) is dict`
ist falsch. Ein Filter, der Typen so vergleicht, besteht jeden Test, den du aus Python aufrufst,
und scheitert im Play. Teste einen Filter auf beiden Wegen: reines Python für die Logik, ein Play
für die Datentypen.

Zwei weitere Punkte aus den Messungen. Einen Wert, den der Filter zurückgibt, verwendet Ansible
so, wie er ist: Ein Dict bleibt ein Dict, ein `int` ein `int`, `None` wird in JSON zu `null`. Und
ansible-lint kennt deine Filter nicht: Im Profil `production` ließ es ein Playbook durch, das einen
Filter verwendete, den es nicht gab. Nur ein Lauf findet einen fehlenden oder falsch geschriebenen
Filter.

### Ein Callback-Plugin

Ein Callback ist eine Klasse, die Ansible bei Ereignissen des Laufs aufruft. `CallbackBase` bringt
das Gerüst mit; deine Klasse setzt ein paar Konstanten und implementiert die Methoden für die
Ereignisse, die sie interessieren:

| Methode | Aufgerufen, wenn |
|---|---|
| `v2_playbook_on_play_start(play)` | ein Play beginnt |
| `v2_runner_on_ok(result)` | ein Task auf einem Host fertig ist (`result.is_changed()` unterscheidet changed von ok) |
| `v2_runner_on_failed(result, ignore_errors=False)` | ein Task auf einem Host gescheitert ist |
| `v2_runner_on_unreachable(result)` | ein Host nicht erreichbar war |
| `v2_playbook_on_stats(stats)` | der Lauf vorbei ist: einmal, nach dem Recap |

`result.host`, `result.task` und `result.result` sind der Host, der Task und die Rückgabewerte des
Moduls (seit ansible-core 2.19; die älteren `_host`, `_task` und `_result` funktionieren noch, und
der Quelltext sieht für 2.23 ihre Abkündigung vor). `stats` enthält die Zähler des Recaps:
`stats.processed` listet jeden Host des Laufs, `stats.failures` und `stats.dark` die Hosts mit
einem gescheiterten Task und die unerreichbaren.

`CALLBACK_TYPE` sagt, welche Art Callback es ist. Genau ein `stdout`-Callback gibt das Play aus
(`default`, `ansible.posix.json`, ...; gewählt mit `stdout_callback`). Jeder andere Callback ist
ein `aggregate`- oder `notification`-Callback und läuft *neben* ihm: Er schreibt eine Datei,
schickt eine Nachricht oder gibt nach dem Recap ein paar eigene Zeilen aus. Ein Callback, der je
Host die Tasks auflistet, die etwas geändert haben:

```bash
mkdir -p /tmp/l19/callback_plugins
cat > /tmp/l19/callback_plugins/changed_tasks.py <<'EOF'
"""Callback of lesson L19: the tasks that changed something, per host."""
from ansible.plugins.callback import CallbackBase

DOCUMENTATION = r"""
name: changed_tasks
type: aggregate
short_description: Lists the tasks that reported changed, per host
description: At the end of the run, one line per host with the tasks that changed something.
options:
  max_names:
    description: How many task names to print per host.
    type: int
    default: 3
    env:
      - name: L19_MAX_NAMES
"""


class CallbackModule(CallbackBase):
    CALLBACK_VERSION = 2.0
    CALLBACK_TYPE = "aggregate"
    CALLBACK_NAME = "changed_tasks"
    CALLBACK_NEEDS_ENABLED = True

    def __init__(self):
        super().__init__()
        self.changed = {}

    def v2_runner_on_ok(self, result):
        if result.is_changed():
            self.changed.setdefault(result.host.get_name(), []).append(result.task.get_name())

    def v2_playbook_on_stats(self, stats):
        limit = self.get_option("max_names")
        self._display.banner("CHANGED TASKS")
        for host in sorted(stats.processed):
            names = self.changed.get(host, [])
            line = f"{host}: {len(names)} changed"
            if names[:limit]:
                line += " - " + ", ".join(names[:limit])
            self._display.display(line)
EOF
cat > /tmp/l19/change.yml <<'EOF'
---
- name: Two tasks, one of them changes only on the first run
  hosts: targets
  tasks:
    - name: A file in /var/tmp
      ansible.builtin.copy:
        content: "L19\n"
        dest: /var/tmp/l19-demo
        mode: "0644"
    - name: Read it back
      ansible.builtin.command: cat /var/tmp/l19-demo
      changed_when: false
EOF
cd /tmp/l19 && ANSIBLE_CALLBACKS_ENABLED=changed_tasks ansible-playbook change.yml
```

Nach dem Recap folgt ein Block `CHANGED TASKS` mit `debian: 1 changed - A file in /var/tmp` und
dasselbe für die anderen sieben. Führe die letzte Zeile noch einmal aus: Jetzt meldet jeder Host
`0 changed` - der Callback ist zu einem kleinen Idempotenz-Bericht geworden. Sein Zustand lebt im
Objekt (`self.changed`): Ansible legt je Lauf eine Instanz an und ruft ihre Methoden der Reihe
nach auf.

### Einen Callback aktivieren und ihm Optionen geben

`CALLBACK_NEEDS_ENABLED = True` heißt: Der Callback läuft nur, wenn sein Name in
`callbacks_enabled` steht (`ANSIBLE_CALLBACKS_ENABLED`, eine kommagetrennte Liste). Ohne die
Konstante führt Ansible ihn aus, wann immer es ihn findet - jedes Playbook neben diesem Verzeichnis
würde die Dateien des Callbacks schreiben. Gemessen mit ansible-core 2.22: Auch ein *leeres*
`ANSIBLE_CALLBACKS_ENABLED=` hielt einen solchen Callback still; nur eine nicht gesetzte Variable
ließ ihn laufen.

Im Lab aktivierst du einen Callback mit der Umgebungsvariablen, nicht mit einer `ansible.cfg`
neben dem Playbook: Der Control-Node setzt `ANSIBLE_CONFIG=/lab/ansible/ansible.cfg`, und Ansible
liest nur diese eine Datei - eine `./ansible.cfg` wird ignoriert. Das Ad-hoc-Kommando `ansible`
lädt überhaupt keine zusätzlichen Callbacks, solange `ANSIBLE_LOAD_CALLBACK_PLUGINS=1` nicht
gesetzt ist.

Eine Option eines Callbacks wird in seinem `DOCUMENTATION`-String erklärt: ein Default und woher
ein Wert kommen kann - `env`-Einträge, `ini`-Einträge (`[callback_<name>]` in `ansible.cfg`).
`get_option()` liefert den Wert, der gilt. Ohne `DOCUMENTATION`-String gibt es keine Optionen, und
`get_option()` scheitert. Den String liest auch `ansible-doc`:

```bash
ansible debian -m ansible.builtin.file -a "path=/var/tmp/l19-demo state=absent"
cd /tmp/l19 && L19_MAX_NAMES=0 ANSIBLE_CALLBACKS_ENABLED=changed_tasks ansible-playbook change.yml | tail -n 8
ansible-doc -t callback -M /tmp/l19/callback_plugins changed_tasks
```

debian hat die Datei wieder geändert und meldet `debian: 1 changed`, jetzt ohne den Namen des
Tasks. `ansible-doc` gibt die Beschreibung aus, die Option `max_names` mit `set_via: env:
L19_MAX_NAMES`, `default: 3` und `TYPE: aggregate`.

Jetzt die wichtigste Eigenschaft von Callbacks: **Ein Fehler in einem Callback lässt den Lauf
nicht scheitern.** Ansible fängt die Ausnahme ab, gibt `[WARNING]: Callback dispatch
'v2_playbook_on_stats' failed for plugin '<name>': <message>` aus, und der Lauf endet mit
Exit-Code 0 - auch dann, wenn der Callback den Report schreiben sollte, auf den eine Pipeline
wartet. Wer sich auf die Datei eines Callbacks verlässt, muss prüfen, dass sie existiert, und die
Ausgabe nach dieser Warnung durchsuchen.

### Daten ans Ende des Laufs übergeben: `set_stats`

Ein Callback sieht Task-Ergebnisse, aber das meiste, was ein Play weiß, steht in Variablen. Die
Aktion `ansible.builtin.set_stats` übergibt Daten ans Ende des Laufs: Ansible bewahrt sie auf, und
in `v2_playbook_on_stats` stehen sie in `stats.custom` - unter dem Namen des Hosts bei `per_host:
true`, unter `_run` bei `per_host: false`. Die eingebaute Bildschirmausgabe kann sie ebenfalls
ausgeben (`show_custom_stats`). Wie sich zwei Aufrufe mit demselben Schlüssel verbinden, hängt von
`aggregate` ab:

```bash
cat > /tmp/l19/stats.yml <<'EOF'
---
- name: Data for the end of the run
  hosts: debian,alpine
  gather_facts: false
  tasks:
    - name: Twice the same keys
      ansible.builtin.set_stats:
        data:
          runs: 1
          seen: ["{{ inventory_hostname }}"]
        per_host: false
      loop: [1, 2]
EOF
cd /tmp/l19 && ANSIBLE_SHOW_CUSTOM_STATS=1 ansible-playbook stats.yml | tail -n 4
```

`CUSTOM STATS` zeigt `RUN: runs: 4 seen: - debian - debian - alpine - alpine` (die Hosts in
irgendeiner Reihenfolge). Mit dem Default `aggregate: true` werden Zahlen addiert, Listen
aneinandergehängt und Dicts zusammengeführt; `aggregate: false` ersetzt den alten Wert. Eine Zahl,
die eine Rolle bei jedem Lauf übergibt, verdoppelt sich also, wenn die Rolle zweimal läuft - sag es
im Task, oder ersetze.

Zwei weitere Fakten zählen für einen Report. `set_stats` läuft auch unter `--check`. Und ein Host,
der vor dem `set_stats`-Task scheitert oder nicht erreichbar ist, hat überhaupt keinen Eintrag in
`stats.custom` - er steht stattdessen in `stats.failures` oder `stats.dark`, und in
`stats.processed`. Ein Report, der nur aus `stats.custom` entsteht, schweigt genau über die Hosts,
die er nennen sollte.

Wenn du fertig bist, entferne die Demo-Datei und das Verzeichnis:

```bash
ansible targets -m ansible.builtin.file -a "path=/var/tmp/l19-demo state=absent"
rm -rf /tmp/l19
```

## CIS-Hintergrund

Die Benchmarks verlangen einen Zustand; ein Audit ist der Nachweis, dass eine Flotte ihn hat. Ein
Nachweis ist nur so gut wie seine Lücken. Ein Report, der 7 von 8 Hosts als konform führt und den
unerreichbaren weglässt, sagt für die Flotte "konform", und das ist die falsche Antwort. Ein
Callback sieht jeden Host des Laufs, also kann er den Host nennen, für den er keine Daten hat - der
Report von 5.01, den ein Task schreibt, kann das nicht. Bewertungswerkzeuge ziehen dieselbe Linie:
Eine Kontrolle, die nicht bewertet wurde, ist weder bestanden noch durchgefallen, und ein Score
zählt nur, was bewertet wurde.

Auch Code braucht das Vertrauen, das die Tasks einer Rolle durch Lint, Checks und Tests bekommen
(L18). Ein Filter in Python lässt sich mit einer Handvoll Fälle testen - ein Status, mit dem
niemand gerechnet hat, gar keine Befunde, das Runden - bevor er eine Zahl berechnet, die in einem
Audit-Report landet.

## Plattformunterschiede

Ein Plugin läuft auf dem Control-Node, also unterscheiden sich die acht Targets nur in den Daten,
die es erreichen. Für die Probe-Rolle von 6.02 mit der Ausnahme aus ihrem Starter-`site.yml`, auf
frischen Targets (nach 0.02) gemessen:

| os_family | Hosts | `/etc/gshadow` | Befunde von `cis_probe` (Level 1) |
|---|---|---|---|
| Debian | debian, ubuntu | vorhanden | 5 fail, 1 excepted, 1 out of profile |
| RedHat | rocky, alma, fedora | vorhanden | 5 fail, 1 excepted, 1 out of profile |
| Suse | opensuse | fehlt | 4 fail, 1 not applicable, 1 excepted, 1 out of profile |
| Alpine | alpine | fehlt | 4 fail, 1 not applicable, 1 excepted, 1 out of profile |
| Archlinux | arch | vorhanden | 5 fail, 1 excepted, 1 out of profile |

Ein Filter, der Status zählt, muss also mit jedem Status umgehen, auch mit denen, die auf manchen
Hosts keinen Befund haben.

### In den Lab-Containern

Nichts Besonderes: Python und Ansible laufen im Control-Node, und die Plugins auch. Ein Host, der
nicht erreichbar ist, ist leicht gebaut - ein Inventar-Eintrag mit `ansible_host: 127.0.0.1` und
`ansible_port: 1` scheitert innerhalb einer Sekunde mit `Connection refused`.

## Stolperfallen

| Symptom | Ursache | Abhilfe |
|---|---|---|
| `No filter named 'by_family'` | das Playbook liegt nicht neben `filter_plugins/` (oder kommt von `/dev/stdin`) | das Verzeichnis neben das Playbook legen, oder `ANSIBLE_FILTER_PLUGINS` setzen |
| Der Filter funktioniert aus Python und scheitert im Play | er vergleicht `type(x) is list`; ein Play übergibt Lazy-Container | `isinstance(x, list)` |
| `The filter plugin '<name>' failed: 'Alpine'` | ein `KeyError` ist aus dem Filter entkommen | die Eingabe prüfen und `AnsibleFilterError` mit einer Meldung werfen, die das Problem nennt |
| ansible-lint besteht, der Lauf scheitert an einem unbekannten Filter | Lint löst Filter nicht auf | das Playbook ausführen |
| Der Callback tut nichts | `CALLBACK_NEEDS_ENABLED = True` und sein Name steht nicht in `callbacks_enabled` | `ANSIBLE_CALLBACKS_ENABLED=<name>` (eine `./ansible.cfg` wird ignoriert, wenn `ANSIBLE_CONFIG` gesetzt ist) |
| Der Callback läuft in jedem Playbook des Verzeichnisses | `CALLBACK_NEEDS_ENABLED` fehlt | auf `True` setzen |
| `[WARNING]: Callback dispatch ... failed for plugin '<name>'`, Exit-Code 0 | eine Ausnahme im Callback; Ansible warnt nur | den Code korrigieren; eine Pipeline die Ausgabedatei und diese Warnung prüfen lassen |
| `get_option()` scheitert mit `'<option>'` | kein `DOCUMENTATION`-String, oder die Option steht nicht darin | die Option in `DOCUMENTATION` erklären |
| Eine Zahl in `stats.custom` ist doppelt so hoch | `set_stats` mit `aggregate: true` addiert Zahlen zweier Aufrufe | `aggregate: false`, oder ein Aufruf je Lauf |
| Ein gescheiterter Host fehlt im Report | er hat keinen Eintrag in `stats.custom` | über `stats.processed` gehen und `stats.failures` und `stats.dark` ansehen |

## Übungen

| Übung | Was diese Lektion vorbereitet |
|---|---|
| [6.02](../../exercises/stage6-beyond-the-benchmark/6.02-own-plugins/README.de.md) | ein Filter-Plugin und seine Fehler, die Datentypen eines Plays, ein Callback-Plugin mit einer dokumentierten Option, seine Aktivierung, `set_stats` und die Statistik am Ende des Laufs |

Starte eine Übung mit `lab start <id>`; `lab show <id>` zeigt ihre README.

## Selbstkontrolle

1. Was unterscheidet ein Modul von einem Plugin, und wo läuft jedes?

   <details><summary>Antwort</summary>

   Ein Modul wird auf das Target kopiert und läuft dort; es ändert oder liest den Host und liefert
   JSON. Ein Plugin läuft in Ansible auf dem Control-Node und erweitert Ansible selbst - ein Filter
   in einem Ausdruck, ein Lookup, die Verbindung, die Bildschirmausgabe. Ein Filter läuft nie auf
   einem Target, auch dann nicht, wenn der Task, der ihn verwendet, es tut.

   </details>

2. Dein Filter besteht alle seine pytest-Fälle, aber das Play scheitert mit `by_family expects a
   dict, not _AnsibleLazyTemplateDict`. Was ist falsch?

   <details><summary>Antwort</summary>

   Der Filter prüft den Typ mit `type(data) is dict` (oder einem Vergleich der Typnamen). Aus einem
   Play bekommt er einen Lazy-Container, eine Unterklasse von `dict`, die an diesem Vergleich
   scheitert. `isinstance(data, dict)` nimmt ihn an. Teste Filter einmal auch über ein Play, nicht
   nur aus Python.

   </details>

3. Eine Pipeline führt `ansible-playbook` mit deinem Report-Callback aus, bekommt Exit-Code 0 und
   lädt den Report hoch - der einen Tag alt ist. Wie kann das passieren?

   <details><summary>Antwort</summary>

   Der Callback hat eine Ausnahme geworfen, bevor er die Datei schrieb. Ansible gibt nur
   `[WARNING]: Callback dispatch ... failed for plugin '<name>'` aus und ändert den Exit-Code
   nicht, also blieb die alte Datei liegen. Die Pipeline muss die alte Datei vor dem Lauf
   entfernen, prüfen, dass eine neue existiert, und diese Warnung als Fehler behandeln.

   </details>

4. Eine Rolle ruft `set_stats` mit `data: {checked: 7}` und `per_host: true` auf. Ein Playbook wendet
   die Rolle zweimal auf dieselben Hosts an. Was findet ein Callback in `stats.custom`?

   <details><summary>Antwort</summary>

   `checked: 14` für jeden Host: Mit dem Default `aggregate: true` werden Zahlen zweier Aufrufe
   addiert (Listen würden aneinandergehängt, Dicts zusammengeführt). Mit `aggregate: false` ersetzt
   der zweite Aufruf den ersten, und der Wert bleibt 7.

   </details>

5. Warum kann ein Callback die Hosts nennen, die gescheitert oder nicht erreichbar waren, ein
   Report-Task am Ende eines Plays aber nicht?

   <details><summary>Antwort</summary>

   Ein Host, der scheitert, fällt für den Rest des Plays heraus, also läuft ein späterer Task - und
   ein `run_once`-Task, der an localhost delegiert ist - für ihn nie, und `set_stats`-Daten hat er
   auch keine. `v2_playbook_on_stats` des Callbacks läuft einmal nach dem Lauf und bekommt die
   Statistik jedes Hosts: `stats.processed`, `stats.failures`, `stats.dark`.

   </details>

## Weiterführendes

- [Ansible: developing plugins](https://docs.ansible.com/projects/ansible/latest/dev_guide/developing_plugins.html) - die Plugin-Typen, `get_option()`, Dokumentations-Strings, Beispiele für Callbacks und Filter
- [Ansible: adding plugins locally](https://docs.ansible.com/projects/ansible/latest/dev_guide/developing_locally.html) - die Verzeichnisse und Pfade, die Ansible durchsucht
- [Ansible: callback plugins](https://docs.ansible.com/projects/ansible/latest/plugins/callback.html) - stdout- und andere Callbacks, `callbacks_enabled`
- [Ansible: filter plugins](https://docs.ansible.com/projects/ansible/latest/plugins/filter.html) - woher Filter kommen, wie man sie auflistet
- [`ansible.builtin.set_stats`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/set_stats_module.html) - `per_host`, `aggregate`
- [Glossar](../GLOSSARY.de.md) - Begriffe dieser Lektion: callback plugin, `callbacks_enabled`, custom stats (`set_stats`), filter
  plugin, lazy container, plugin, stdout callback
