# L19 - Own plugins: filters and callbacks

*[Deutsch](L19-own-plugins.de.md)*

| Exercises | CIS sections | Reading time | Builds on |
|---|---|---|---|
| 6.02 | - | ~25 min | L04, L10 |

The compliance report of 5.01 counts its findings with a Jinja loop over a `namespace` - it works,
but nobody can test it, and a new status breaks it without a word. The report is also written by
a task, so a host that failed before that task is simply missing from it. This lesson moves both
jobs into Python: a *filter plugin* computes a value from data and can be tested like any
function, a *callback plugin* sees the whole run - every host, also those that failed or could
not be reached - and acts at its end.

## Learning goals

After this lesson you can ...

- [ ] tell modules from plugins, and say where Ansible looks for a plugin
- [ ] write a filter plugin, call it from a play and from plain Python, and make its errors name the problem
- [ ] explain what a filter receives from a play, and why `type(x) is list` is false there
- [ ] write a callback plugin with a documented option, enable it, and read the run's statistics at its end
- [ ] hand data from a play to the end of the run with `set_stats`, and predict how values of two calls combine
- [ ] recognise a broken callback, although the run still ends with exit code 0

## Theory

### Plugins run on the control node

A *module* is copied to a target and runs there; its result comes back as JSON. A *plugin* runs
inside Ansible itself, on the control node, and extends what Ansible can do: filters and tests in
Jinja expressions, lookups, the connection to a host, the inventory, the screen output. Each kind
is a *plugin type* with a directory name of its own:

| Type | Directory | Used as |
|---|---|---|
| filter | `filter_plugins/` | in a Jinja expression, after the pipe: `name(arg)` |
| test | `test_plugins/` | `{{ x is name }}` |
| lookup | `lookup_plugins/` | `lookup('name', ...)` |
| callback | `callback_plugins/` | reacts to events of the run (task started, host failed, run ended) |

Ansible finds a plugin in four places, measured with ansible-core 2.21:

- next to the **playbook file**: `filter_plugins/` in the directory of `site.yml` (a playbook read
  from `/dev/stdin` has no such directory);
- in a **role** that the play uses: `roles/<name>/filter_plugins/`, and a role's
  `callback_plugins/` too;
- in the **configured paths**: `[defaults] filter_plugins` / `callback_plugins` in `ansible.cfg`,
  or `ANSIBLE_FILTER_PLUGINS` / `ANSIBLE_CALLBACK_PLUGINS`;
- in a **collection**, addressed by its FQCN (`community.general.dict_kv`).

A plugin found in one of the first three places has no collection: Ansible lists it as
`ansible.legacy.<name>`. For a role or a project that is fine; to share plugins between projects,
put them into a collection.

### A filter plugin

A filter is a Python function. Ansible loads every `.py` file of a filter directory, looks for a
class `FilterModule` and calls its method `filters()`, which returns a dict from filter names to
functions. The value left of the `|` becomes the first argument, the values in the parentheses
follow:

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

debian and ubuntu print `ssh`, the other six `sshd`. This is the per-family lookup of L04 -
`ssh_service[ansible_facts.os_family] | default(ssh_service.default)` - with one difference: when
neither the family nor a default is there, the expression gives an undefined value somewhere
later, and the filter stops at once and says why:

```bash
cd /tmp/l19 && ansible-playbook demo.yml -l debian,alpine -e '{"ssh_service": {"Debian": "ssh"}}'
```

alpine fails with `The filter plugin 'by_family' failed: by_family: no entry for 'Alpine' and no
'default' (keys: Debian)`, debian still prints `ssh`. Raise `AnsibleFilterError` for a problem in
the data; Ansible puts every exception of a filter into the same line, so what helps is the
message. A filter that lets a `KeyError` escape reports only `failed: 'Alpine'`.

A filter is an ordinary function, so it can be tested without Ansible, from Python or pytest:

```bash
cd /tmp/l19 && python3 -c 'import sys; sys.path.insert(0, "filter_plugins"); from l19_filters import by_family; print(by_family({"Debian": "ssh", "default": "sshd"}, "Alpine"))'
ansible-doc -t filter -l -M /tmp/l19/filter_plugins 2>/dev/null | grep by_family
```

The first line prints `sshd`. The second shows how Ansible sees the filter:
`ansible.legacy.by_family UNDOCUMENTED`. A filter in a plain directory can be documented by a YAML
file with the filter's name next to the `.py` file (keys `DOCUMENTATION`, `EXAMPLES`, `RETURN`);
`ansible-doc -t filter` then shows it.

### Data from a play: lazy containers and clear errors

What a filter receives from a play is not always a plain `list` or `dict`. ansible-core 2.19 and
later template lazily: a list or dict from the variables arrives as
`_AnsibleLazyTemplateList` or `_AnsibleLazyTemplateDict`, which templates its items when they are
read. These classes derive from `list` and `dict`, so `isinstance(data, dict)` is true and
`for`, `in`, `len()` and `.get()` work as usual - but `type(data) is dict` is false. A filter that
compares types that way passes every test you call from Python and fails in the play. Test a
filter both ways: plain Python for the logic, one play for the data types.

Two more points from the measurements. A value the filter returns is used as it is: a dict stays a
dict, an `int` an `int`, `None` becomes `null` in JSON. And ansible-lint does not know your
filters: in the `production` profile it passed a playbook that used a filter which did not exist.
Only a run finds a missing or misspelled filter.

### A callback plugin

A callback is a class that Ansible calls on events of the run. `CallbackBase` provides the
plumbing; your class sets a few constants and implements the methods for the events it cares
about:

| Method | Called when |
|---|---|
| `v2_playbook_on_play_start(play)` | a play starts |
| `v2_runner_on_ok(result)` | a task finished on a host (`result.is_changed()` tells changed from ok) |
| `v2_runner_on_failed(result, ignore_errors=False)` | a task failed on a host |
| `v2_runner_on_unreachable(result)` | a host could not be reached |
| `v2_playbook_on_stats(stats)` | the run is over: once, after the recap |

`result.host`, `result.task` and `result.result` are the host, the task and the module's return
values (since ansible-core 2.19; the older `_host`, `_task` and `_result` still work, and the
source marks them for deprecation in 2.23). `stats` holds the counters of the recap:
`stats.processed` lists every host of the run, `stats.failures` and `stats.dark` the hosts with a
failed task and the unreachable ones.

`CALLBACK_TYPE` says what kind of callback it is. Exactly one `stdout` callback prints the play
(`default`, `ansible.posix.json`, ...; chosen with `stdout_callback`). Every other callback is an
`aggregate` or `notification` callback and runs *next to* it: it writes a file, sends a message, or
prints a few lines of its own after the recap. A callback that lists, per host, the tasks that
changed something:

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

After the recap comes a block `CHANGED TASKS` with `debian: 1 changed - A file in /var/tmp` and
the same for the other seven. Run the last line again: every host now says `0 changed` - the
callback has become a small idempotence report. Its state lives in the object (`self.changed`): Ansible creates
one instance per run and calls its methods in order.

### Enabling a callback and giving it options

`CALLBACK_NEEDS_ENABLED = True` means: the callback runs only when its name is in
`callbacks_enabled` (`ANSIBLE_CALLBACKS_ENABLED`, a comma-separated list). Without the constant,
Ansible runs it whenever it finds it - every playbook next to that directory would write the
callback's files. Measured with ansible-core 2.21: an *empty* `ANSIBLE_CALLBACKS_ENABLED=` also
kept such a callback quiet; only an unset variable let it run.

In the lab, enable a callback with the environment variable, not with an `ansible.cfg` next to the
playbook: the control node sets `ANSIBLE_CONFIG=/lab/ansible/ansible.cfg`, and Ansible reads only
that one file - a `./ansible.cfg` is ignored. The ad-hoc command `ansible` loads no extra
callbacks at all unless `ANSIBLE_LOAD_CALLBACK_PLUGINS=1` is set.

An option of a callback is declared in its `DOCUMENTATION` string: a default, and where a value can
come from - `env` entries, `ini` entries (`[callback_<name>]` in `ansible.cfg`). `get_option()`
returns the value that applies. Without a `DOCUMENTATION` string there are no options, and
`get_option()` fails. The string is also what `ansible-doc` reads:

```bash
ansible debian -m ansible.builtin.file -a "path=/var/tmp/l19-demo state=absent"
cd /tmp/l19 && L19_MAX_NAMES=0 ANSIBLE_CALLBACKS_ENABLED=changed_tasks ansible-playbook change.yml | tail -n 8
ansible-doc -t callback -M /tmp/l19/callback_plugins changed_tasks
```

debian changed the file again and says `debian: 1 changed`, now without the task name. `ansible-doc` prints the description, the
option `max_names` with `set_via: env: L19_MAX_NAMES`, `default: 3`, and `TYPE: aggregate`.

Now the most important property of callbacks: **an error in a callback does not fail the run.**
Ansible catches the exception, prints `[WARNING]: Callback dispatch 'v2_playbook_on_stats' failed
for plugin '<name>': <message>`, and the run ends with exit code 0 - also when the callback was
supposed to write the report that a pipeline waits for. Whoever relies on a callback's file must
check that the file exists, and search the output for that warning.

### Handing data to the end of the run: `set_stats`

A callback sees task results, but most of what a play knows lives in variables. The action
`ansible.builtin.set_stats` hands data to the end of the run: Ansible keeps it, and in
`v2_playbook_on_stats` it is in `stats.custom` - under the host's name with `per_host: true`, under
`_run` with `per_host: false`. The built-in screen output can print it as well
(`show_custom_stats`). How two calls with the same key combine depends on `aggregate`:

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

`CUSTOM STATS` shows `RUN: runs: 4 seen: - debian - debian - alpine - alpine` (in some order of
the hosts). With the default `aggregate: true` numbers are added, lists are joined and dicts are
merged; `aggregate: false` replaces the old value. A count that a role hands over every time it
runs is therefore doubled when the role runs twice - say so in the task, or replace.

Two more facts matter for a report. `set_stats` also runs under `--check`. And a host that fails
before the `set_stats` task, or cannot be reached, has no entry in `stats.custom` at all - it is
in `stats.failures` or `stats.dark` instead, and in `stats.processed`. A report built only from
`stats.custom` is silent about exactly the hosts it should name.

When you are done, remove the demo file and the directory:

```bash
ansible targets -m ansible.builtin.file -a "path=/var/tmp/l19-demo state=absent"
rm -rf /tmp/l19
```

## CIS background

The benchmarks ask for a state; an audit is evidence that a fleet has it. Evidence is only as good
as its gaps. A report that lists 7 of 8 hosts as compliant and leaves out the one that was
unreachable says "compliant" for the fleet, and that is the wrong answer. A callback sees every
host of the run, so it can name the host it has no data for - the report of 5.01, written by a
task, cannot. Assessment tools draw the same line: a control that was not assessed is neither a
pass nor a fail, and a score counts only what was assessed.

Code also needs the trust that the role's tasks get from lint, checks and tests (L18). A filter
in Python can be tested with a handful of cases - a status nobody expected, no findings at all,
rounding - before it computes a number that ends up in an audit report.

## Platform differences

A plugin runs on the control node, so the eight targets differ only in the data that reaches it.
For the probe role of 6.02 with the exception from its starter `site.yml`, on fresh targets (after
0.02), measured:

| os_family | Hosts | `/etc/gshadow` | Findings of `cis_probe` (Level 1) |
|---|---|---|---|
| Debian | debian, ubuntu | exists | 5 fail, 1 excepted, 1 out of profile |
| RedHat | rocky, alma, fedora | exists | 5 fail, 1 excepted, 1 out of profile |
| Suse | opensuse | missing | 4 fail, 1 not applicable, 1 excepted, 1 out of profile |
| Alpine | alpine | missing | 4 fail, 1 not applicable, 1 excepted, 1 out of profile |
| Archlinux | arch | exists | 5 fail, 1 excepted, 1 out of profile |

A filter that counts statuses must therefore handle every status, also those with no finding on
some hosts.

### In the lab containers

Nothing special: Python and Ansible run in the control node, and so do the plugins. A host that
cannot be reached is easy to make - an inventory entry with `ansible_host: 127.0.0.1` and
`ansible_port: 1` fails within a second with `Connection refused`.

## Pitfalls

| Symptom | Cause | Fix |
|---|---|---|
| `No filter named 'by_family'` | the playbook is not next to `filter_plugins/` (or comes from `/dev/stdin`) | put the directory next to the playbook, or set `ANSIBLE_FILTER_PLUGINS` |
| The filter works from Python and fails in the play | it compares `type(x) is list`; a play hands over lazy containers | `isinstance(x, list)` |
| `The filter plugin '<name>' failed: 'Alpine'` | a `KeyError` escaped the filter | check the input and raise `AnsibleFilterError` with a message that names the problem |
| ansible-lint passes, the run fails on an unknown filter | lint does not resolve filters | run the playbook |
| The callback does nothing | `CALLBACK_NEEDS_ENABLED = True` and its name is not in `callbacks_enabled` | `ANSIBLE_CALLBACKS_ENABLED=<name>` (a `./ansible.cfg` is ignored when `ANSIBLE_CONFIG` is set) |
| The callback runs in every playbook of the directory | `CALLBACK_NEEDS_ENABLED` is missing | set it to `True` |
| `[WARNING]: Callback dispatch ... failed for plugin '<name>'`, exit code 0 | an exception in the callback; Ansible only warns | fix the code; let a pipeline check the output file and this warning |
| `get_option()` fails with `'<option>'` | no `DOCUMENTATION` string, or the option is not in it | declare the option in `DOCUMENTATION` |
| A count in `stats.custom` is twice too high | `set_stats` with `aggregate: true` adds numbers of two calls | `aggregate: false`, or one call per run |
| A failed host is missing from the report | it has no `stats.custom` entry | walk `stats.processed` and look at `stats.failures` and `stats.dark` |

## Exercises

| Exercise | What this lesson prepares |
|---|---|
| [6.02](../../exercises/stage6-beyond-the-benchmark/6.02-own-plugins/README.md) | a filter plugin and its errors, the data types of a play, a callback plugin with a documented option, enabling it, `set_stats` and the statistics at the end of the run |

Start an exercise with `lab start <id>`; `lab show <id>` prints its README.

## Self-check

1. What is the difference between a module and a plugin, and where does each run?

   <details><summary>Answer</summary>

   A module is copied to the target and runs there; it changes or reads the host and returns JSON.
   A plugin runs inside Ansible on the control node and extends Ansible itself - a filter in an
   expression, a lookup, the connection, the screen output. A filter never runs on a target, even
   when the task that uses it does.

   </details>

2. Your filter passes all its pytest cases, but the play fails with `by_family expects a dict, not
   _AnsibleLazyTemplateDict`. What is wrong?

   <details><summary>Answer</summary>

   The filter tests the type with `type(data) is dict` (or a comparison of type names). From a play
   it gets a lazy container, a subclass of `dict`, which fails that comparison. `isinstance(data,
   dict)` accepts it. Test filters once through a play as well, not only from Python.

   </details>

3. A pipeline runs `ansible-playbook` with your report callback, gets exit code 0 and uploads the
   report - which is a day old. How can that happen?

   <details><summary>Answer</summary>

   The callback raised an exception before it wrote the file. Ansible only prints `[WARNING]:
   Callback dispatch ... failed for plugin '<name>'` and does not change the exit code, so the old
   file stayed. The pipeline must remove the old file before the run, check that a new one exists,
   and treat that warning as an error.

   </details>

4. A role calls `set_stats` with `data: {checked: 7}` and `per_host: true`. A playbook applies the
   role twice to the same hosts. What does a callback find in `stats.custom`?

   <details><summary>Answer</summary>

   `checked: 14` for every host: with the default `aggregate: true`, numbers of two calls are
   added (lists would be joined, dicts merged). With `aggregate: false` the second call replaces
   the first, and the value stays 7.

   </details>

5. Why can a callback name the hosts that failed or could not be reached, while a report task at
   the end of a play cannot?

   <details><summary>Answer</summary>

   A host that fails is removed from the rest of the play, so a later task - and a `run_once` task
   delegated to localhost - never runs for it, and it has no `set_stats` data either. The
   callback's `v2_playbook_on_stats` runs once after the run and gets the statistics of every host:
   `stats.processed`, `stats.failures`, `stats.dark`.

   </details>

## Further reading

- [Ansible: developing plugins](https://docs.ansible.com/projects/ansible/latest/dev_guide/developing_plugins.html) - the plugin types, `get_option()`, documentation strings, callback and filter examples
- [Ansible: adding plugins locally](https://docs.ansible.com/projects/ansible/latest/dev_guide/developing_locally.html) - the directories and paths Ansible searches
- [Ansible: callback plugins](https://docs.ansible.com/projects/ansible/latest/plugins/callback.html) - stdout and other callbacks, `callbacks_enabled`
- [Ansible: filter plugins](https://docs.ansible.com/projects/ansible/latest/plugins/filter.html) - where filters come from, how to list them
- [`ansible.builtin.set_stats`](https://docs.ansible.com/projects/ansible/latest/collections/ansible/builtin/set_stats_module.html) - `per_host`, `aggregate`
- [Glossary](../GLOSSARY.md) - terms of this lesson: callback plugin, `callbacks_enabled`, custom stats (`set_stats`), filter
  plugin, lazy container, plugin, stdout callback
