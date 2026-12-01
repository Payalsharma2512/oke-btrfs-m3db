#!/usr/bin/env bash
set -euo pipefail

mount_base="${MOUNT_BASE:-/mnt/m3db-btrfs}"

pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }

replicas=("$@")
if (( $# == 0 )); then replicas=(rep0 rep1 rep2); fi
for replica in "${replicas[@]}"; do
  case "$replica" in rep0|rep1|rep2) ;; *) fail "unknown replica: $replica";; esac
  mount_path="${mount_base}/${replica}"
  echo "=== ${replica}: ${mount_path} ==="
  findmnt "$mount_path" >/dev/null || fail "${mount_path} is not mounted"
  fstype="$(findmnt -n -o FSTYPE "$mount_path")"
  [ "$fstype" = "btrfs" ] || fail "${mount_path} is ${fstype}, not btrfs"
  options="$(findmnt -n -o OPTIONS "$mount_path")"
  printf '%s\n' "$options" | grep -q 'compress=zstd:3' || fail "${mount_path} missing compress=zstd:3"
  printf '%s\n' "$options" | grep -q 'noatime' || fail "${mount_path} missing noatime"
  btrfs filesystem show "$mount_path" >/dev/null || fail "btrfs filesystem show failed for ${mount_path}"
  btrfs filesystem usage "$mount_path" >/dev/null || fail "btrfs filesystem usage failed for ${mount_path}"
  lsblk -f
  findmnt "$mount_path"
  df -Th "$mount_path"
  pass "${replica} mounted as Btrfs with expected options"
done

