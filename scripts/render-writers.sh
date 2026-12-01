#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
count=${1:-}
case "$count" in
  6|12|24|48|72) ;;
  *) echo "Usage: bash scripts/render-writers.sh {6|12|24|48|72}" >&2; exit 2 ;;
esac
for ((slot=0; slot<count/3; slot++)); do
  printf '%s\n' '---'
  sed -e "s/__SLOT__/$slot/g" -e "s/__COUNT__/$count/g" kubernetes/karpenter/writer-slot.yaml
done
