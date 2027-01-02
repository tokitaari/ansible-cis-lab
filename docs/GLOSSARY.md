# Glossary

*[Deutsch](GLOSSARY.de.md)*

Short explanations of the terms that the lessons and exercises use, sorted by the English
term as it appears in Ansible, in the code and in the manual pages. Each entry links to the
lesson section that explains it in depth. In the lab, `lab lesson <n>` opens a lesson and
`lab docs glossary` this page.


## A

- **ad-hoc command** - `ansible <pattern> -m <module> -a <arguments>`: one module on many hosts, without a playbook. Good for looking at the current state. ([L00](lessons/L00-lab-and-ansible-basics.md#inventory-and-patterns))
- **AIDE** - Advanced Intrusion Detection Environment: stores checksums and attributes of files in a database (the baseline) and reports later what differs from it. ([L09](lessons/L09-auditing-and-integrity.md#aide-baseline-check-update))
- **allow and deny lists** - `cron.allow` / `cron.deny` and `at.allow` / `at.deny` decide who may use `crontab` and `at`. An existing allow file wins; they do not touch jobs that already exist. ([L06](lessons/L06-job-schedulers.md#who-may-schedule-allow-and-deny-lists))
- **`always` (tag)** - Special tag: the task runs even when `--tags` selects other tags. Only `--skip-tags always` stops it. ([L07](lessons/L07-roles-tags-project-structure.md#tags-choosing-what-runs))
- **ansible-builder** - Tool that turns an execution environment definition (`execution-environment.yml`, schema version 3) into a build context (`ansible-builder create`) and builds the image with Podman or Docker (`build`). ([L20](lessons/L20-execution-environments.md#the-definition-file))
- **ansible-navigator** - Command-line tool that runs playbooks in an execution environment with Podman or Docker: `ansible-navigator run site.yml --eei <image>`. ([L20](lessons/L20-execution-environments.md#where-ees-run))
- **`any_errors_fatal`** - Play keyword: a failure on one host ends the play for all hosts. ([L14](lessons/L14-production-rollout.md#failure-semantics-who-stops-when-something-fails))
- **applicability** - Whether a rule is meant for the scanned system. OpenSCAP decides it for the whole benchmark, a group and a rule; if it is not, the result is `notapplicable`, which says nothing about the host. ([L21](lessons/L21-scanning-with-openscap.md#why-a-rule-is-notapplicable))
- **ARF** - Asset Reporting Format: one XML file with the data stream, the results of a scan and data about the host, made for systems that collect scans. ([L21](lessons/L21-scanning-with-openscap.md#results-arf-and-the-report))
- **`assert`** - `ansible.builtin.assert` fails when a condition is false - the tool to check input before the first change. ([L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#exceptions-are-records-and-input-is-validated-before-anything-runs))
- **`async` / `poll` / `async_status`** - Run a task in the background on the target: `async` is the maximum run time in seconds, `poll: 0` returns at once, `async_status` asks for the result later. ([L09](lessons/L09-auditing-and-integrity.md#long-running-tasks-async-poll-and-async_status))
- **at** - Schedules a job that runs once at a given time (`atd` runs it). ([L06](lessons/L06-job-schedulers.md#where-jobs-come-from-and-whose-authority-they-run-under))
- **attack surface** - Everything an attacker can reach or misuse. Hardening reduces it in layers: installed, running, enabled at boot. ([L03](lessons/L03-base-hardening.md#attack-surface-in-layers-installed-running-enabled))
- **audit mode** - A run of the role that only checks and reports, and changes nothing. In the lab it uses the same tasks as the enforce mode, run as a dry run. ([L10](lessons/L10-compliance-reporting.md#one-code-path-for-audit-and-enforce))
- **auditd** - The daemon that writes the records of the kernel's audit subsystem to disk. Which events are recorded is set by audit rules; `augenrules` merges the files in `/etc/audit/rules.d/` and loads them. ([L09](lessons/L09-auditing-and-integrity.md#the-audit-subsystem-kernel-records-daemon-stores))
- **authselect** - The Red Hat family's tool that writes the PAM stack from a profile. Hand edits of the generated files are overwritten. ([L08](lessons/L08-accounts-and-pam.md#pam-types-controls-and-who-writes-the-stack))
- **Automated / Manual** - Assessment status of a CIS recommendation: an *Automated* one can be checked by a tool and counts in the CIS-CAT score, a *Manual* one needs a person. Before November 2020: Scored / Not Scored. ([L01](lessons/L01-cis-benchmarks.md#anatomy-of-a-recommendation))

## B

- **batch** - One group of hosts in a rollout with `serial`. The next batch starts when the previous one has finished. ([L14](lessons/L14-production-rollout.md#batches-batch-lists-and-the-check-after-each-batch))
- **`become`** - Ansible's privilege escalation: the task runs as another user on the target, as root by default (in the lab via sudo). ([L00](lessons/L00-lab-and-ansible-basics.md#the-lab-one-control-node-eight-targets))
- **bindep** - Format for system package requirements: one package per line with platform and profile selectors, e.g. `openssh-clients [platform:rpm]`. ansible-builder installs only the lines without a profile. ([L20](lessons/L20-execution-environments.md#from-the-definition-to-the-image-create-the-context-four-stages))
- **`blacklist` (modprobe)** - Tells `modprobe` to ignore a module's own aliases. It does not stop an explicit load by name; `install <module> /bin/false` does. ([L05](lessons/L05-kernel-modules-and-sysctl.md#kernel-modules-who-loads-them-and-what-modprobed-can-stop))
- **`block` / `rescue` / `always`** - Groups tasks. `rescue` runs when a task in the block fails, `always` runs in every case - a way back after a failed change. ([L02](lessons/L02-safe-changes.md#a-way-back-order-the-risk))
- **build context (ansible-builder)** - The directory `ansible-builder create` writes: a `Dockerfile` (Docker) or `Containerfile` (Podman) and `_build/` with the requirements and scripts. A container runtime builds the image from it. ([L20](lessons/L20-execution-environments.md#from-the-definition-to-the-image-create-the-context-four-stages))

## C

- **callback plugin** - Python class in `callback_plugins/` that Ansible calls on events of a run (task done, host failed, run over). One `stdout` callback prints the play; others write files or a summary next to it, and an error in them only gives a warning. ([L19](lessons/L19-own-plugins.md#a-callback-plugin))
- **`callbacks_enabled`** - List of the callbacks that run although they set `CALLBACK_NEEDS_ENABLED = True`; in the lab set as `ANSIBLE_CALLBACKS_ENABLED`, because `ANSIBLE_CONFIG` makes Ansible ignore a `./ansible.cfg`. ([L19](lessons/L19-own-plugins.md#enabling-a-callback-and-giving-it-options))
- **canary** - The first, small batch of a rollout, chosen for variety. A problem shows there before the whole fleet has changed. ([L14](lessons/L14-production-rollout.md#batches-batch-lists-and-the-check-after-each-batch))
- **capability flag** - A value in the platform data that says what a platform can do (`..._supported: false`). Tasks ask about the capability, not about the operating system. ([L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#platform-data-and-capability-flags))
- **`changed` / `ok`** - Task results: `changed` means the module changed the system, `ok` that it was already in the described state. A second run of a correct playbook reports only `ok`. ([L00](lessons/L00-lab-and-ansible-basics.md#idempotency-describe-the-state-not-the-steps))
- **`changed_when` / `failed_when`** - Override how Ansible judges a task result. `raw`, `command` and `shell` cannot know whether they changed something, so you tell them. ([L00](lessons/L00-lab-and-ansible-basics.md#how-a-module-runs))
- **check mode** - `--check`: modules report what they would change without changing it. Some cannot predict (`raw`, `command`) and are skipped unless `check_mode: false` is set. ([L02](lessons/L02-safe-changes.md#check-mode-what-it-can-and-cannot-predict))
- **CIS Benchmark** - A configuration guide for one platform, written in a consensus process by the Center for Internet Security, made of numbered recommendations. ([L01](lessons/L01-cis-benchmarks.md#what-a-cis-benchmark-is))
- **CIS Controls** - CIS's prioritised list of safeguards for a whole organisation (version 8.1). Not the same as the Benchmarks, which configure single systems. ([L01](lessons/L01-cis-benchmarks.md#what-a-cis-benchmark-is))
- **CIS-CAT** - CIS's assessment tool: checks a system against a Benchmark and computes a score. ([L01](lessons/L01-cis-benchmarks.md#what-a-cis-benchmark-is))
- **collection** - The unit in which modules, plugins and roles are shipped, for example `ansible.posix` or `community.general`. Its name is the first part of the FQCN. ([L05](lessons/L05-kernel-modules-and-sysctl.md#collections-where-ansibleposixsysctl-comes-from))
- **compliance report** - The per-host results of an audit, collected into one document (in the lab JSON and Markdown) that shows which control passes where. ([L10](lessons/L10-compliance-reporting.md#from-per-host-results-to-one-report))
- **ComplianceAsCode** - The project that writes rules, tests and fixes for many distributions and builds the content of the SCAP Security Guide (SSG) from them. ([L22](lessons/L22-complianceascode-and-tailoring.md#the-sources-rule-control-file-profile-product))
- **control (lab catalogue)** - One entry of `cis-catalogue/controls.yml`: a CIS section the lab automates, with its level, platforms and exercises. ([L01](lessons/L01-cis-benchmarks.md#the-lab-catalogue-controlsyml-and-metayml))
- **control file** - In ComplianceAsCode: a YAML file that maps the recommendations of a benchmark to rules, values and levels. Profiles select from it. ([L22](lessons/L22-complianceascode-and-tailoring.md#the-sources-rule-control-file-profile-product))
- **control node** - The machine on which Ansible runs and from which it connects to the targets - in the lab the `control` container. ([L00](lessons/L00-lab-and-ansible-basics.md#the-lab-one-control-node-eight-targets))
- **CPE** - Common Platform Enumeration: names for operating systems and software, e.g. `cpe:/o:debian:debian_linux:13`. OpenSCAP uses them to decide whether content fits a host. ([L21](lessons/L21-scanning-with-openscap.md#why-a-rule-is-notapplicable))
- **cron** - The daemon that runs recurring jobs from the crontabs, `/etc/crontab`, `/etc/cron.d` and the periodic directories. It ignores files whose owner or mode it does not accept. ([L06](lessons/L06-job-schedulers.md#where-jobs-come-from-and-whose-authority-they-run-under))
- **custom facts** - Files in `/etc/ansible/facts.d/*.fact` on a target: static JSON or INI, or an executable that prints JSON. They appear under `ansible_local`. ([L10](lessons/L10-compliance-reporting.md#custom-facts-hosts-that-describe-themselves))
- **custom stats (`set_stats`)** - Data that a play hands to the end of the run with `ansible.builtin.set_stats`, per host or for the run; a callback reads it in `stats.custom`. With `aggregate: true` numbers of two calls are added. ([L19](lessons/L19-own-plugins.md#handing-data-to-the-end-of-the-run-set_stats))

## D

- **data stream** - One XML file that holds the checklist, the tests and the platform names of a SCAP content, e.g. `ssg-debian13-ds.xml`. ([L21](lessons/L21-scanning-with-openscap.md#what-a-scanner-needs-engine-and-content))
- **dead-man switch** - A timed job that undoes a risky change unless you confirm it in time. If the change cuts your connection, the host repairs itself. ([L13](lessons/L13-host-firewall-nftables.md#a-change-you-may-not-survive-the-dead-man-switch))
- **default driver (Molecule)** - Molecule's only built-in driver. With `managed: false` it creates and destroys nothing: the scenario runs against the hosts of an inventory you pass. ([L18](lessons/L18-testing-roles.md#molecule-scenarios-and-sequences))
- **`defaults/` and `vars/`** - Two variable directories of a role: `defaults/` has the lowest precedence and is the interface for users, `vars/` has a high precedence and holds internal data. ([L07](lessons/L07-roles-tags-project-structure.md#defaults-and-vars-an-interface-and-internal-data))
- **`delegate_to` / `run_once`** - `delegate_to` runs a task on another host (often `localhost`, the control node), `run_once` runs it for the first host of the batch only. ([L10](lessons/L10-compliance-reporting.md#from-per-host-results-to-one-report), [L14](lessons/L14-production-rollout.md#preflight-and-gate-check-before-you-change))
- **diff mode** - `--diff`: shows changes to files line by line. With `--check` it is a preview of the change. ([L00](lessons/L00-lab-and-ansible-basics.md#idempotency-describe-the-state-not-the-steps), [L02](lessons/L02-safe-changes.md#check-mode-what-it-can-and-cannot-predict))
- **drop-in** - A file in a `.d` directory that the main configuration includes (`sshd_config.d`, `sudoers.d`, `sysctl.d`). The order of the files decides which value wins. ([L03](lessons/L03-base-hardening.md#sshd-several-files-one-effective-value))

## E

- **enforce mode** - The run of the role that changes the targets to the described state. It shares its code path with the audit mode. ([L10](lessons/L10-compliance-reporting.md#one-code-path-for-audit-and-enforce))
- **exception** - A documented deviation from a control: a record with control id, reason and expiry date, validated before anything runs. ([L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#exceptions-are-records-and-input-is-validated-before-anything-runs))
- **execution environment (EE)** - Container image with a control node made for running automation: Python, ansible-core, ansible-runner, collections, Python and system packages. AWX, Automation Platform and ansible-navigator run jobs in one. ([L20](lessons/L20-execution-environments.md#what-an-execution-environment-contains))

## F

- **facts** - Data Ansible gathers about a host (module `setup`), for example `ansible_facts.os_family`. In the lab the families are `Debian`, `RedHat`, `Suse`, `Alpine` and `Archlinux`. ([L00](lessons/L00-lab-and-ansible-basics.md#facts))
- **faillock** - PAM module (`pam_faillock`) that locks an account after a number of failed logins; settings in `faillock.conf`, the `faillock` command shows and resets the counter. ([L08](lessons/L08-accounts-and-pam.md#two-modules-on-the-stack-pwquality-and-faillock))
- **filter plugin** - Python function used after `|` in a Jinja expression, found through a class `FilterModule` in `filter_plugins/` (next to the playbook, in a role, in a collection). It reports a problem with `AnsibleFilterError`. ([L19](lessons/L19-own-plugins.md#a-filter-plugin))
- **finding** - The result of one control on one host, kept as data with a status - not a failed task that stops the run. ([L10](lessons/L10-compliance-reporting.md#findings-are-data-not-failures))
- **`first_found`** - Lookup that returns the first existing file from a list - written from the most specific name (distribution) to a generic one. ([L07](lessons/L07-roles-tags-project-structure.md#defaults-and-vars-an-interface-and-internal-data), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#platform-data-and-capability-flags))
- **fixture (pytest)** - A value pytest hands to a test function by the name of its argument. testinfra's `host` fixture runs the function once per host. ([L18](lessons/L18-testing-roles.md#testinfra-tests-in-python-against-real-hosts))
- **`ForwardToSyslog`** - journald setting: hand a copy of every message to a traditional syslog daemon over a socket. An rsyslog that receives with `imuxsock` needs it, one that reads the journal (`imjournal`) does not. ([L15](lessons/L15-system-logging.md#one-message-several-paths))
- **FQCN** - Fully qualified collection name of a module, such as `ansible.builtin.copy`. The `production` profile of ansible-lint demands it. ([L05](lessons/L05-kernel-modules-and-sysctl.md#collections-where-ansibleposixsysctl-comes-from))

## G

- **Galaxy** - Ansible's hub for roles and collections. `ansible-galaxy install -r requirements.yml` installs them; pin a version or a commit. ([L14](lessons/L14-production-rollout.md#community-roles-galaxy-git-and-what-to-read-before-you-run))
- **gate** - A check at the start of a rollout that refuses to go on without an explicit confirmation: a variable without default and an `assert`. ([L14](lessons/L14-production-rollout.md#preflight-and-gate-check-before-you-change))
- **`gpgcheck`** - dnf, dnf5 and zypper option: check the signature of every package against the imported keys. It stands in `[main]` and in each repository section, and the repository value wins; dnf5 calls it `pkg_gpgcheck`. ([L16](lessons/L16-package-signatures.md#dnf-and-dnf5-gpgcheck-in-two-places))
- **`group_vars` / `host_vars`** - Directories next to the inventory or the playbook; a file named like a group or host sets variables for it. ([L04](lessons/L04-platform-differences-as-data.md#where-variables-come-from))
- **GRUB password** - A superuser and a PBKDF2 hash (`password_pbkdf2`, made with `grub-mkpasswd-pbkdf2`) that GRUB asks for before anyone edits the boot entries; with `--unrestricted` the entries still boot without it. ([L17](lessons/L17-what-containers-cannot-show.md#the-bootloader))

## H

- **handler** - A task that runs only when a changed task notifies it (`notify`), once, at the end of the play or at `meta: flush_handlers`. ([L02](lessons/L02-safe-changes.md#handlers-act-only-when-something-changed))
- **hook (netfilter)** - A point in the kernel's packet path (`input`, `output`, `forward`, ...) where an nftables chain is attached. ([L13](lessons/L13-host-firewall-nftables.md#who-writes-rules-tables-hooks-and-your-own-table))
- **`hostvars`** - The variables and facts of every host in the inventory, readable from any host - the way to build one report from many hosts. ([L00](lessons/L00-lab-and-ansible-basics.md#facts))

## I

- **idempotence step (Molecule)** - Molecule runs the converge playbook a second time and fails if a task reports `changed`. It finds tasks that change on every run, not a wrong state. ([L18](lessons/L18-testing-roles.md#a-ladder-of-tests))
- **idempotency** - Running the same playbook again changes nothing once the state is reached. You describe the state, not the steps. ([L00](lessons/L00-lab-and-ansible-basics.md#idempotency-describe-the-state-not-the-steps))
- **immutable audit configuration** - `-e 2` as the last audit rule locks the rules until the next reboot; nothing can change them, not even root. ([L09](lessons/L09-auditing-and-integrity.md#rule-files-load-order-and-the-lock))
- **`import_tasks` / `include_tasks`** - Static and dynamic inclusion: `import_tasks` is resolved when the playbook is read, `include_tasks` at run time (file name from a variable, in a loop). ([L07](lessons/L07-roles-tags-project-structure.md#import_tasks-and-include_tasks-static-and-dynamic))
- **`include_vars`** - Loads a variables file at run time; its values have a high precedence. ([L07](lessons/L07-roles-tags-project-structure.md#defaults-and-vars-an-interface-and-internal-data), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#platform-data-and-capability-flags))
- **interpreter discovery** - How Ansible picks the Python on a target. A host without Python (Alpine before 0.02) can only be reached with `raw`. ([L00](lessons/L00-lab-and-ansible-basics.md#how-a-module-runs))
- **inventory** - The list of hosts and groups Ansible works on. The lab groups its eight targets by family (`debian_family`, `redhat_family`, ...). ([L00](lessons/L00-lab-and-ansible-basics.md#inventory-and-patterns))

## J

- **Jinja2** - The template language of Ansible: `{{ expression }}`, filters such as `| default(...)`, and `{% ... %}` statements. ([L04](lessons/L04-platform-differences-as-data.md#jinja2-in-ansible-expressions-filters-undefined-values))
- **journald** - `systemd-journald`, the logging service of systemd hosts: owns `/dev/log` and stores the messages in a binary journal (`journalctl`), volatile in `/run/log/journal` or persistent in `/var/log/journal`. ([L15](lessons/L15-system-logging.md#where-the-journal-is-stored-storage-flush-and-size))

## K

- **keyring** - A file or directory of public keys whose signatures a package manager accepts: the `Signed-By` file and `trusted.gpg.d` of apt, the rpm key database, `/etc/pacman.d/gnupg` of pacman, `/etc/apk/keys` of apk. ([L16](lessons/L16-package-signatures.md#what-a-signature-proves))

## L

- **lazy container** - How ansible-core 2.19 and later hand lists and dicts to a plugin: subclasses of `list` and `dict` that template their items when read. `isinstance()` accepts them, `type(x) is list` does not. ([L19](lessons/L19-own-plugins.md#data-from-a-play-lazy-containers-and-clear-errors))
- **Level 1 / Level 2** - CIS profiles: Level 1 is the practical base with little impact, Level 2 adds defence in depth that may cost function. The lab selects with `cis_level`. ([L01](lessons/L01-cis-benchmarks.md#profiles-and-levels), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#a-profile-is-a-value))
- **lint profile** - ansible-lint's rule sets, each extending the previous one: `min`, `basic`, `moderate`, `safety`, `shared`, `production`. ([L07](lessons/L07-roles-tags-project-structure.md#linting-a-role))
- **`listen` (handlers)** - Handler keyword: several handlers listen to one topic, a task notifies the topic, and the handlers run in the order of the `handlers:` section. ([L15](lessons/L15-system-logging.md#handlers-that-belong-together-listen))
- **`login.defs`** - Defaults of the shadow tools for new accounts: password aging (`PASS_MAX_DAYS`, ...) and the hash method (`ENCRYPT_METHOD`). Existing accounts keep their values. ([L08](lessons/L08-accounts-and-pam.md#aging-hashing-and-where-defaults-come-from))
- **loop** - `loop:` repeats a task for every item of a list; `item` is the current element. ([L04](lessons/L04-platform-differences-as-data.md#loops-over-data))
- **LSM** - Linux Security Module: a security framework compiled into the kernel, such as SELinux or AppArmor; `/sys/kernel/security/lsm` lists the active ones. A container uses the host's. ([L17](lessons/L17-what-containers-cannot-show.md#mandatory-access-control-selinux-and-apparmor))

## M

- **MAC** - Mandatory access control: rules set by a policy that no file owner can change, not even root - SELinux labels, AppArmor profiles. The opposite of the owner-set file permissions. ([L17](lessons/L17-what-containers-cannot-show.md#mandatory-access-control-selinux-and-apparmor))
- **management channel** - The way you administer a host - SSH and sudo. A mistake there locks you out, so these changes need the most care. ([L03](lessons/L03-base-hardening.md#sudo-drop-ins-order-and-the-management-channel))
- **mask (drop-in)** - A file in `/etc` with the name of a vendor drop-in replaces it; a symlink of that name to `/dev/null` removes it. `systemd-analyze cat-config` shows the result. ([L15](lessons/L15-system-logging.md#journald-files-drop-ins-and-the-value-in-effect))
- **`max_fail_percentage`** - Play keyword: ends the run when more than this percentage of the hosts in the current batch has failed. ([L14](lessons/L14-production-rollout.md#failure-semantics-who-stops-when-something-fails))
- **mode (file)** - The permission bits of a file. Write it as a quoted string (`"0644"`): YAML reads `644` as a decimal number. A CIS mode is a maximum - stricter passes. ([L03](lessons/L03-base-hardening.md#modes-bits-notation-and-why-compliance-is-a-bound))
- **`modprobe.d`** - Configuration directories of `modprobe`. `install <module> /bin/false` stops a load by name; kmod reads the files in name order and uses the first `install` line it finds. ([L05](lessons/L05-kernel-modules-and-sysctl.md#kernel-modules-who-loads-them-and-what-modprobed-can-stop))
- **module** - The unit of work: Ansible copies it to the target and runs it with Python (except `raw`), and it reports `ok`, `changed` or `failed`. ([L00](lessons/L00-lab-and-ansible-basics.md#how-a-module-runs))
- **Molecule** - Test framework for roles: runs the test sequence of a scenario (converge, idempotence, verify ...) against test instances or hosts that exist. ([L18](lessons/L18-testing-roles.md#molecule-scenarios-and-sequences))
- **mount options** - Flags the kernel applies to a whole mount: `nodev` ignores device files, `nosuid` ignores set-user-ID bits, `noexec` refuses to start programs. The options in effect are in `/proc/self/mounts`; `ansible_facts.mounts` leaves out `tmpfs` mounts. ([L17](lessons/L17-what-containers-cannot-show.md#partitions-and-mount-options))
- **mutation testing** - Breaking what a test checks on purpose, to see the test fail. A test that stays green when its subject is broken tests nothing. ([L18](lessons/L18-testing-roles.md#expected-values-and-tests-that-can-fail))

## N

- **namespaced parameter** - A sysctl key with one copy per namespace (most `net.*` keys): a container can set its own. A global key belongs to the host kernel and is shared. ([L05](lessons/L05-kernel-modules-and-sysctl.md#one-kernel-many-views-namespaced-and-global-parameters))
- **nftables** - The Linux packet filter (`nft`): tables hold chains, chains hold rules. A file loaded with `nft -f` is applied as one transaction - all or nothing. ([L13](lessons/L13-host-firewall-nftables.md#who-writes-rules-tables-hooks-and-your-own-table))
- **`no_log`** - Hides a task's arguments and result from the output. It does not stop a secret that a template writes into a file. ([L12](lessons/L12-secrets-with-ansible-vault.md#no_log-what-it-hides-and-what-it-does-not))
- **NTS** - Network Time Security: authenticates the answers of a time server with TLS-derived keys, so a forged server cannot shift the clock. chrony supports it; Ubuntu enables it by default since 25.10. ([L17](lessons/L17-what-containers-cannot-show.md#time-synchronisation))

## O

- **OpenSCAP** - Open-source scanner for SCAP content; the command is `oscap`. It evaluates rules, writes results and reports, and generates fixes. ([L21](lessons/L21-scanning-with-openscap.md#what-a-scanner-needs-engine-and-content))
- **OVAL** - Open Vulnerability and Assessment Language: the format of the technical tests in a data stream - which file, package or value is checked. ([L21](lessons/L21-scanning-with-openscap.md#what-a-scanner-needs-engine-and-content))

## P

- **PAM** - Pluggable Authentication Modules: per service a stack of modules with a type (`auth`, `account`, `password`, `session`) and a control (`required`, `sufficient`, ...). ([L08](lessons/L08-accounts-and-pam.md#pam-types-controls-and-who-writes-the-stack))
- **pattern** - An expression that selects hosts from the inventory: `targets:!alpine_family` (all but a group), `debian_family:redhat_family` (union). ([L00](lessons/L00-lab-and-ansible-basics.md#inventory-and-patterns))
- **pause (lab)** - `./lab.sh pause` stops the containers of the lab and keeps their state, `./lab.sh resume` starts them again. `./lab.sh down` instead removes them: after `up` the targets are fresh. ([L00](lessons/L00-lab-and-ansible-basics.md#the-lab-one-control-node-eight-targets))
- **`pkg_gpgcheck`** - zypper option for the package signature check. Unset, it is on only while the repository metadata are not validly signed, so it reads `0` after a refresh; in dnf5 it is the name of `gpgcheck`. ([L16](lessons/L16-package-signatures.md#zypper-three-switches-and-a-service))
- **platform data** - Values that differ per platform (package names, paths, groups), kept in data files instead of a `when` at every task. ([L04](lessons/L04-platform-differences-as-data.md#one-task-many-platforms-data-instead-of-conditions), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#platform-data-and-capability-flags))
- **plugin** - Code that runs inside Ansible on the control node and extends it - filter, test, lookup, callback, connection, inventory. A module, in contrast, runs on the target. ([L19](lessons/L19-own-plugins.md#plugins-run-on-the-control-node))
- **preflight** - The first play of a rollout: it only checks what the change needs and fails before anything has changed. ([L14](lessons/L14-production-rollout.md#preflight-and-gate-check-before-you-change))
- **profile (CIS)** - A set of recommendations for one purpose: level (1 or 2) and kind of system (Server or Workstation). In a role a profile is simply a value. ([L01](lessons/L01-cis-benchmarks.md#profiles-and-levels), [L11](lessons/L11-profiles-exceptions-and-data-driven-roles.md#a-profile-is-a-value))
- **pwquality** - PAM module (`pam_pwquality`) that checks a new password against rules such as minimum length and character classes; settings in `pwquality.conf`. ([L08](lessons/L08-accounts-and-pam.md#two-modules-on-the-stack-pwquality-and-faillock))

## R

- **`raw`** - Module that sends a command over SSH without Python on the target - for the bootstrap. It cannot tell whether it changed something and is skipped in check mode. ([L00](lessons/L00-lab-and-ansible-basics.md#how-a-module-runs))
- **recommendation (CIS)** - A numbered item of a Benchmark with profile, assessment status, description, rationale, audit and remediation. Numbers can move between Benchmark versions. ([L01](lessons/L01-cis-benchmarks.md#anatomy-of-a-recommendation))
- **`register`** - Stores a task's result in a variable that later tasks use, for example in a `when`. ([L02](lessons/L02-safe-changes.md#conditionals-skip-what-does-not-apply))
- **`requires` (meta.yml)** - Lab: the exercises whose target state an exercise builds on. `lab start` warns when you have not passed them. ([L01](lessons/L01-cis-benchmarks.md#the-lab-catalogue-controlsyml-and-metayml))
- **reset (lab)** - `./lab.sh reset <host|all>` on the host recreates targets in their original, non-compliant state. ([L00](lessons/L00-lab-and-ansible-basics.md#the-lab-one-control-node-eight-targets))
- **role** - A directory with a fixed layout (`tasks/`, `handlers/`, `defaults/`, `vars/`, `templates/`, `files/`, `meta/`) that a play uses as one unit. ([L07](lessons/L07-roles-tags-project-structure.md#a-role-is-a-directory-with-a-contract))
- **rsyslog** - A traditional syslog daemon: rules of facility and priority send messages to files or to other hosts. `rsyslogd -N1` checks the whole configuration. ([L15](lessons/L15-system-logging.md#rsyslog-rules-two-syntaxes-and-a-check-of-the-whole-configuration))

## S

- **salt** - A random value mixed into a password hash so that equal passwords give different hashes. A fixed salt makes `password_hash` idempotent. ([L12](lessons/L12-secrets-with-ansible-vault.md#hashing-a-password-salt-and-idempotency))
- **SCAP** - Security Content Automation Protocol: the NIST family of formats for automated checks, among them XCCDF, OVAL and CPE. ([L21](lessons/L21-scanning-with-openscap.md#what-a-scanner-needs-engine-and-content))
- **scenario (Molecule)** - A directory `molecule/<name>/` with `molecule.yml`, `converge.yml` and the tests; `molecule test -s <name>` runs it. ([L18](lessons/L18-testing-roles.md#molecule-scenarios-and-sequences))
- **secret masking** - Since ansible-core 2.22 Ansible registers values it knows to be secret (vault values, the vault password, sensitive module options) and prints every occurrence as `$REDACTED$`. A changed copy, such as a `b64encode` of the value, is not masked. ([L12](lessons/L12-secrets-with-ansible-vault.md#no_log-what-it-hides-and-what-it-does-not))
- **`serial`** - Play keyword: runs the play in batches - a number, a percentage or a list such as `[1, "50%", "100%"]`. ([L14](lessons/L14-production-rollout.md#batches-batch-lists-and-the-check-after-each-batch))
- **shadow** - `/etc/shadow` holds the password hashes and the aging fields of the accounts; ordinary users may not read it. The hash starts with `$id$`, which names the algorithm. ([L08](lessons/L08-accounts-and-pam.md#account-databases-passwd-shadow-and-what-the-password-field-says))
- **`SigLevel`** - pacman setting in `[options]` or a repository section: how strictly (`Required`, `Optional`, `Never`) and against which keys (`TrustedOnly`, `TrustAll`) packages and databases are checked. `pacman-conf` prints the values in effect. ([L16](lessons/L16-package-signatures.md#pacman-siglevel-and-one-keyring))
- **`Signed-By`** - apt source option (deb822 field, `signed-by=` in the one-line format): the keyring that alone may sign this source. Without it every key in `/etc/apt/trusted.gpg.d/` counts. ([L16](lessons/L16-package-signatures.md#apt-signed-release-files-and-signed-by))
- **sshd effective value** - sshd reads its main file and drop-ins in order and, for almost every keyword, uses the first value. `sshd -T` prints what is in effect. ([L03](lessons/L03-base-hardening.md#sshd-several-files-one-effective-value))
- **stdout callback** - The one callback that prints the play (`default`, `ansible.posix.json` ...), chosen with `stdout_callback`. Every other callback runs next to it. ([L19](lessons/L19-own-plugins.md#a-callback-plugin))
- **sudoers** - The sudo configuration (`/etc/sudoers` and `sudoers.d`). A broken file can cost you root, so a new one is tested before it is used (`validate`). ([L03](lessons/L03-base-hardening.md#sudo-drop-ins-order-and-the-management-channel))
- **sysctl** - Kernel parameters under `/proc/sys`. The running value is what counts; files in the `sysctl.d` directories set it at boot, in the order of their names. ([L05](lessons/L05-kernel-modules-and-sysctl.md#sysctl-running-value-file-and-the-order-of-files))
- **syslogd (BusyBox)** - The syslog daemon of Alpine (OpenRC service `syslog`): writes `/var/log/messages` and rotates it itself (`-s`, `-b`). ([L15](lessons/L15-system-logging.md#busybox-syslogd-and-openrc))
- **systemd timer** - A unit that starts a service on a schedule - one of the places jobs run outside of cron. ([L06](lessons/L06-job-schedulers.md#other-places-jobs-hide))

## T

- **tag** - A label on tasks, blocks or roles; `--tags` and `--skip-tags` choose what runs. `always` and `never` are special. ([L07](lessons/L07-roles-tags-project-structure.md#tags-choosing-what-runs))
- **tailoring** - A small XML file with a profile that extends a profile of a data stream: rules on or off, other values. The content itself stays unchanged. ([L22](lessons/L22-complianceascode-and-tailoring.md#tailoring-a-small-file-next-to-the-content))
- **target** - A host Ansible manages (managed node). The lab has eight: debian, ubuntu, rocky, alma, fedora, opensuse, arch, alpine. ([L00](lessons/L00-lab-and-ansible-basics.md#the-lab-one-control-node-eight-targets))
- **template** - `ansible.builtin.template` renders a Jinja2 file with the variables of the host and writes the result to the target. ([L04](lessons/L04-platform-differences-as-data.md#templates-files-rendered-from-variables))
- **test oracle** - Where the expected value of a test comes from. It must not be the code under test: a test that reads a role's own variables passes on every wrong value in them. ([L18](lessons/L18-testing-roles.md#expected-values-and-tests-that-can-fail))
- **test sequence (Molecule)** - The steps that `molecule test` runs, in order; `scenario.test_sequence` sets them. ([L18](lessons/L18-testing-roles.md#molecule-scenarios-and-sequences))
- **testinfra** - pytest plugin that tests the state of hosts in Python (`host.file()`, `host.service()` ...). Its `ansible://` backend reads an Ansible inventory and connects with its own `ssh`. ([L18](lessons/L18-testing-roles.md#testinfra-tests-in-python-against-real-hosts))
- **`TMOUT`** - Shell variable: an idle interactive shell exits after this many seconds. Set in a profile script, so a non-interactive Ansible task does not see it. ([L08](lessons/L08-accounts-and-pam.md#login-shells-where-umask-and-tmout-live))
- **`trusted=yes`** - apt source option (`Trusted: yes` in deb822): accept the source without a valid signature - without a warning. ([L16](lessons/L16-package-signatures.md#apt-signed-release-files-and-signed-by))

## U

- **`umask`** - The mask that removes permission bits from new files. Login shells set it in their profile scripts. ([L08](lessons/L08-accounts-and-pam.md#login-shells-where-umask-and-tmout-live))

## V

- **`validate`** - Parameter of `copy`, `template` and others: a command that tests the new file (`%s`) before it replaces the old one. ([L02](lessons/L02-safe-changes.md#validate-test-the-file-before-it-exists))
- **variable precedence** - The rules for which of several definitions of a variable wins: `-e` beats everything, role defaults lose to every other variable. ([L04](lessons/L04-platform-differences-as-data.md#where-variables-come-from))
- **Vault** - Ansible Vault encrypts files or single values with a password; vault ids tell several passwords apart. ([L12](lessons/L12-secrets-with-ansible-vault.md#vault-files-passwords-ids))
- **verifier (Molecule)** - The tool that runs the tests in Molecule's `verify` step: `ansible` (a `verify.yml`) or `testinfra`. ([L18](lessons/L18-testing-roles.md#testinfra-tests-in-python-against-real-hosts))

## W

- **`wait_for_connection`** - Waits until a host answers again - after a change that may have broken the connection. ([L13](lessons/L13-host-firewall-nftables.md#a-change-you-may-not-survive-the-dead-man-switch))
- **`when`** - A condition on a task; the task is skipped when it is false. On a looped task it is evaluated per item. ([L02](lessons/L02-safe-changes.md#conditionals-skip-what-does-not-apply))

## X

- **XCCDF** - Extensible Configuration Checklist Description Format: the checklist in a data stream with rules, values and profiles, and also the format of the results. ([L21](lessons/L21-scanning-with-openscap.md#what-a-scanner-needs-engine-and-content))
