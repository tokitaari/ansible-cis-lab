#!/usr/bin/env bash
# Messskript fuer rootless Podman (Issue #63), laeuft auf dem Host (nicht im Control Node):
#   bash tools/podman-feedback.sh 2>&1 | tee ~/podman-feedback.txt
#   bash tools/podman-feedback.sh --recreate 2>&1 | tee ~/podman-feedback.txt   (zusaetzlich down + up)
# Es startet das Lab (./lab.sh up) und fuehrt Uebung 0.02 aus. Die Ausgabe enthaelt deinen
# Benutzernamen und die UID - vor dem Posten bei Bedarf schwaerzen.
cd "$(git rev-parse --show-toplevel)" || exit 1
RECREATE=0; [[ "${1:-}" == "--recreate" ]] && RECREATE=1
step() { printf '\n=== %s\n' "$*"; }

step "0 Setup"
podman --version 2>&1
type docker 2>&1; docker version 2>&1 | head -12
docker compose version 2>&1 | head -2
command -v podman-compose >/dev/null && podman-compose --version 2>&1 | head -2
podman info --format 'rootless={{.Host.Security.Rootless}} cgroups={{.Host.CgroupsVersion}} manager={{.Host.CgroupManager}} runtime={{.Host.OCIRuntime.Name}}' 2>&1
echo "uid=$(id -u) gid=$(id -g)"; grep "^$USER:" /etc/subuid 2>&1
echo "selinux=$(getenforce 2>&1)  apparmor=$(cat /sys/module/apparmor/parameters/enabled 2>&1)"
echo "cgroup root controllers: $(cat /sys/fs/cgroup/cgroup.controllers 2>&1)"
echo "cgroup delegated to user: $(cat "/sys/fs/cgroup/user.slice/user-$(id -u).slice/user@$(id -u).service/cgroup.controllers" 2>&1)"
git log --oneline -1

step "2 COMPOSE_FILE / -f (erwartet 2, 0, 2 = keep-id bei control und ee)"
echo "env COMPOSE_FILE=${COMPOSE_FILE:-<leer>}  LAB_PODMAN=${LAB_PODMAN:-<leer>}"
echo "COMPOSE_FILE=...    : $(COMPOSE_FILE=compose.yaml:compose.podman.yaml docker compose config 2>&1 | grep -c keep-id)"
echo "LAB_PODMAN=0 (ohne) : $(env -u COMPOSE_FILE docker compose config 2>&1 | grep -c keep-id)"
echo "-f compose.yaml -f .: $(env -u COMPOSE_FILE docker compose -f compose.yaml -f compose.podman.yaml config 2>&1 | grep -c keep-id)"
if command -v podman-compose >/dev/null; then
  echo "podman-compose COMPOSE_FILE: $(COMPOSE_FILE=compose.yaml:compose.podman.yaml podman-compose config 2>&1 | grep -c keep-id)"
  echo "podman-compose ohne       : $(env -u COMPOSE_FILE podman-compose config 2>&1 | grep -c keep-id)"
  echo "podman-compose -f -f      : $(env -u COMPOSE_FILE podman-compose -f compose.yaml -f compose.podman.yaml config 2>&1 | grep -c keep-id)"
fi

step "1 up und keep-id"
./lab.sh up 2>&1 | tail -15
echo "COMPOSE_FILE (Shell)=${COMPOSE_FILE:-<leer>}"
CID="$(docker compose ps -q control 2>/dev/null | head -1)"
[[ -n "$CID" ]] && podman inspect --format 'control userns={{.HostConfig.UsernsMode}} user={{.Config.User}}' "$CID" 2>&1
docker compose exec -T control id learner 2>&1
stat -c '%n owner=%u:%g' work .lab 2>&1; echo "host uid:gid=$(id -u):$(id -g)"

step "3 Targets (systemd, privileged, rootless)"
docker compose ps 2>&1
docker compose exec -T -u learner control ansible targets -m ansible.builtin.raw -a 'cat /proc/1/comm' 2>&1 | tail -20

step "4 Lernfluss 0.02"
docker compose exec -T -u learner control lab start 0.02 2>&1 | tail -8
ls -ln work/0.02 2>&1 | head
touch work/0.02/.host-write-test 2>&1 && echo "host schreibt in work/: ok" && rm -f work/0.02/.host-write-test
docker compose exec -T -u learner control lab check 0.02 2>&1 | tail -8
echo "--- .lab/progress"; cat .lab/progress 2>&1

step "5 Bind-Mount /lab (SELinux-Test nur bei Enforcing)"
docker compose exec -T control ls /lab 2>&1 | head -3
if [[ "$(getenforce 2>/dev/null)" == Enforcing ]]; then
  [[ -n "$CID" ]] && podman logs "$CID" 2>&1 | grep -i -m3 'denied\|permission'
else
  echo "SELinux nicht im Enforcing-Modus - kein :z noetig"
fi

if [[ $RECREATE -eq 1 ]]; then
  step "6 down + up (Targets werden zurueckgesetzt, auf alpine 0.02 erneut noetig)"
  ./lab.sh down 2>&1 | tail -3
  ./lab.sh up 2>&1 | tail -8
  stat -c '%n owner=%u:%g' work .lab 2>&1
fi
step "fertig"
