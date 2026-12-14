#!/bin/bash
# Upload release artifacts to SourceForge (project: pixelos-cancunn, user: dubsteam).
#
# Verified 2026-12-14: rsync over SSH to frs.sourceforge.net works using the
# id_rsa_rafayghafoor key (passphrase-protected; must be loaded in ssh-agent).
#   ssh-add ~/.ssh/id_rsa_rafayghafoor      # unlock first
#
# Usage: ./upload-sf.sh <directory-with-artifacts> [remote-subdir]
set -euo pipefail

SF_USER="dubsteam"
SF_HOST="frs.sourceforge.net"
SF_PROJECT="pixelos-cancunn"

SRC="${1:?usage: upload-sf.sh <dir> [remote-subdir]}"
SUB="${2:-}"

DEST="/home/frs/project/${SF_PROJECT}"
[ -n "$SUB" ] && DEST="$DEST/$SUB"

# Preflight: key must be present and unlocked in the agent.
if ! ssh-add -l 2>/dev/null | grep -q "rafay@rafay"; then
  echo "ERROR: SSH key not loaded. Run: ssh-add ~/.ssh/id_rsa_rafayghafoor" >&2
  exit 1
fi

echo "=== artifacts to upload ==="
ls -la --time-style=+"%Y-%m-%d %H:%M" "$SRC" 2>/dev/null || ls -la "$SRC"
echo
echo "=== destination ==="
echo "${SF_USER}@${SF_HOST}:${DEST}"
echo

read -r -p "Proceed with upload? [y/N] " ans
[ "$ans" = "y" ] || { echo "aborted"; exit 0; }

# --partial lets a dropped 2.5 GB transfer resume; --progress gives visibility.
rsync -avP --partial --inplace \
  -e "ssh -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o ConnectTimeout=30" \
  "$SRC"/ "${SF_USER}@${SF_HOST}:${DEST}/" 2>&1 | grep -viE "post-quantum|store now|openssh.com/pq|^\*\*"

echo
echo "=== verify public URLs ==="
for f in "$SRC"/*; do
  base=$(basename "$f")
  url="https://sourceforge.net/projects/${SF_PROJECT}/files/"
  [ -n "$SUB" ] && url="${url}${SUB}/"
  url="${url}${base}/download"
  printf '%-60s ' "$base"
  curl -s -o /dev/null -w "%{http_code}\n" --max-time 25 -L "$url" || echo "check failed"
done
