#!/bin/sh
SELF=$(readlink -f "$0") || exit 1
HERE=$(dirname "$SELF")
# Detach immediately so the CMU's jci-autoupdate scanner is not blocked
if [ "${1:-}" != "--session" ]; then
  sh "$SELF" --session </dev/null >/dev/null 2>&1 &
  exit 0
fi
exec /bin/sh "$HERE/run.sh"
