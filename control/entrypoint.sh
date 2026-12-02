#!/bin/sh
# Creates the "learner" user with the host user's UID/GID (so files in ./work
# stay editable on the host) and generates the lab SSH key on first start.
set -eu
uid="${LAB_UID:-1000}"
gid="${LAB_GID:-1000}"

if ! getent group learner >/dev/null; then
  groupadd -o -g "$gid" learner
fi
if ! id learner >/dev/null 2>&1; then
  useradd -o -m -u "$uid" -g "$gid" -s /bin/bash learner
fi

if [ ! -s /lab-keys/id_ed25519 ]; then
  ssh-keygen -q -t ed25519 -N '' -C 'ansible-cis-lab' -f /lab-keys/id_ed25519
fi
chown "$uid:$gid" /lab-keys/id_ed25519 /lab-keys/id_ed25519.pub
chmod 0600 /lab-keys/id_ed25519
chmod 0644 /lab-keys/id_ed25519.pub
chmod 0755 /lab-keys

# learner must be able to write both (progress in .lab, issue #63). Not fatal - the lab still
# starts, lab.sh warns again after 'up' and shows the owners on the host.
mkdir -p /lab/work /lab/.lab
for d in /lab/work /lab/.lab; do
  chown "$uid:$gid" "$d" 2>/dev/null \
    || echo "lab-entrypoint: WARNING: cannot chown $d to $uid:$gid" >&2
  setpriv --reuid="$uid" --regid="$gid" --clear-groups test -w "$d" \
    || echo "lab-entrypoint: WARNING: $d (owner $(stat -c %u:%g "$d")) is not writable for learner ($uid:$gid) - see docs/TROUBLESHOOTING.md" >&2
done

exec "$@"
