#!/usr/bin/env bash
set -euo pipefail

LOG="${LOG:-/var/log/prepare-btrfs-worker-volume.log}"
FSTAB="${FSTAB:-/etc/fstab}"
ENV_FILE="${ENV_FILE:-/etc/btrfs-worker.env}"

exec > >(tee -a "${LOG}") 2>&1

fail() {
  echo "ERROR: $*" >&2
  exit 1
}

require() {
  command -v "$1" >/dev/null 2>&1 || fail "required command not found: $1"
}

resolve_dev() {
  readlink -f "$1" 2>/dev/null || true
}

root_disks() {
  local source pk sysdev dev
  source="$(findmnt -n -o SOURCE /)"
  source="$(resolve_dev "${source}")"
  if [ -n "${source}" ]; then
    pk="$(lsblk -no PKNAME "${source}" 2>/dev/null | head -n1 | tr -d '[:space:]' || true)"
    if [ -n "${pk}" ]; then
      echo "/dev/${pk}"
    else
      echo "${source}"
    fi
  fi
  for sysdev in /sys/block/*; do
    dev="/dev/$(basename "${sysdev}")"
    [ -b "${dev}" ] || continue
    if lsblk -nr -o MOUNTPOINTS "${dev}" 2>/dev/null | grep -qx '/'; then
      echo "${dev}"
    fi
  done | sort -u
}

is_root_disk() {
  local dev root
  dev="$(resolve_dev "$1")"
  while read -r root; do
    [ -n "${root}" ] || continue
    root="$(resolve_dev "${root}")"
    [ "${dev}" = "${root}" ] && return 0
  done < <(root_disks)
  return 1
}

install_tools() {
  if command -v dnf >/dev/null 2>&1; then
    dnf install -y btrfs-progs curl jq
  elif command -v apt-get >/dev/null 2>&1; then
    apt-get update
    DEBIAN_FRONTEND=noninteractive apt-get install -y btrfs-progs curl jq util-linux
  fi

  require curl
  require jq
  require lsblk
  require findmnt
  require blkid
  require wipefs
  require mkfs.btrfs
  require btrfs
}

find_by_oci_link() {
  local suffix path dev
  suffix="${EXPECTED_VOLUME_ID##*.}"
  for path in /dev/disk/by-id/*"${suffix}"*; do
    [ -e "${path}" ] || continue
    dev="$(resolve_dev "${path}")"
    [ -b "${dev}" ] || continue
    is_root_disk "${dev}" && continue
    echo "${dev}"
  done | sort -u
}

find_single_non_root_disk_by_size() {
  local expected_bytes sysdev dev size type children mounted candidates
  expected_bytes=$((EXPECTED_VOLUME_SIZE_GBS * 1024 * 1024 * 1024))
  for sysdev in /sys/block/*; do
    dev="/dev/$(basename "${sysdev}")"
    [ -b "${dev}" ] || continue
    case "${dev}" in
      /dev/loop*|/dev/ram*|/dev/sr*|/dev/fd*|/dev/dm-*) continue ;;
    esac
    type="$(lsblk -dn -o TYPE "${dev}" 2>/dev/null | tr -d '[:space:]' || true)"
    [ "${type}" = "disk" ] || continue
    is_root_disk "${dev}" && continue
    size="$(blockdev --getsize64 "${dev}" 2>/dev/null || echo 0)"
    [ "${size}" = "${expected_bytes}" ] || continue
    children="$(lsblk -nr -o NAME "${dev}" | tail -n +2 | wc -l)"
    [ "${children}" -eq 0 ] || continue
    mounted="$(findmnt -n -S "${dev}" -o TARGET 2>/dev/null || true)"
    [ -n "${mounted}" ] && [ "${mounted}" != "${MOUNT_PATH}" ] && continue
    candidates="${candidates:-}${dev}"$'\n'
  done
  printf '%s' "${candidates:-}" | sed '/^$/d' | sort -u
}

wait_for_attachment() {
  local instance_json instance_id candidates count
  instance_json="$(curl -fsS -H "Authorization: Bearer Oracle" "http://169.254.169.254/opc/v2/instance/")"
  instance_id="$(printf '%s' "${instance_json}" | jq -r '.id')"

  echo "instance_ocid=${instance_id}"
  echo "expected_volume_ocid=${EXPECTED_VOLUME_ID}"
  echo "mount_path=${MOUNT_PATH}"

  for _ in $(seq 1 180); do
    candidates="$(find_by_oci_link)"
    if [ -n "${candidates}" ]; then
      echo "${candidates}"
      return 0
    fi

    candidates="$(find_single_non_root_disk_by_size)"
    count="$(printf '%s\n' "${candidates}" | sed '/^$/d' | wc -l)"
    if [ "${count}" -eq 1 ]; then
      echo "${candidates}"
      return 0
    fi
    [ "${count}" -gt 1 ] && fail "multiple candidate data disks found while waiting for attachment: ${candidates}"
    sleep 10
  done

  fail "expected data volume did not appear on this instance"
}

select_device() {
  local candidates count
  for _ in $(seq 1 60); do
    candidates="$(find_by_oci_link)"
    count="$(printf '%s\n' "${candidates}" | sed '/^$/d' | wc -l)"
    if [ "${count}" -eq 1 ]; then
      printf '%s\n' "${candidates}" | sed '/^$/d'
      return 0
    fi

    candidates="$(find_single_non_root_disk_by_size)"
    count="$(printf '%s\n' "${candidates}" | sed '/^$/d' | wc -l)"
    if [ "${count}" -eq 1 ]; then
      printf '%s\n' "${candidates}" | sed '/^$/d'
      return 0
    fi
    [ "${count}" -gt 1 ] && fail "multiple candidate data disks found: ${candidates}"
    sleep 5
  done

  lsblk -f || true
  fail "could not positively identify the attached data volume"
}

inspect_and_prepare() {
  local device fs sig uuid mounted_at
  device="$1"
  echo "selected_device=${device}"
  lsblk -f "${device}" || true
  wipefs -n "${device}" || true

  is_root_disk "${device}" && fail "selected device is the root disk"
  [ "$(lsblk -dn -o TYPE "${device}")" = disk ] || fail "expected a whole disk"
  [ "$(lsblk -nr -o NAME "${device}" | wc -l)" -eq 1 ] || fail "disk has partitions or dependent devices"
  fs="$(lsblk -dn -o FSTYPE "${device}" | tr -d '[:space:]')"
  sig="$(wipefs -n "${device}" | tail -n +2 | wc -l)"
  mounted_at="$(findmnt -n -S "${device}" -o TARGET 2>/dev/null || true)"

  [ -n "${mounted_at}" ] && [ "${mounted_at}" != "${MOUNT_PATH}" ] && fail "selected device is already mounted at ${mounted_at}"

  if [ -z "${fs}" ] && [ "${sig}" -eq 0 ]; then
    modprobe btrfs || true
    mkfs.btrfs -L "${BTRFS_LABEL}" "${device}"
  elif [ "${fs}" = "btrfs" ]; then
    echo "Existing Btrfs filesystem detected; preserving it."
  else
    fail "device has existing non-Btrfs data or signatures; refusing to format"
  fi

  uuid="$(blkid -s UUID -o value "${device}")"
  [ -n "${uuid}" ] || fail "could not read Btrfs filesystem UUID"

  mkdir -p "${MOUNT_PATH}"
  if ! grep -qE "^[^#]+[[:space:]]+${MOUNT_PATH//\//\\/}[[:space:]]+btrfs[[:space:]]" "${FSTAB}"; then
    echo "UUID=${uuid} ${MOUNT_PATH} btrfs defaults,${MOUNT_OPTIONS},space_cache=v2 0 0" >> "${FSTAB}"
  fi

  if ! findmnt "${MOUNT_PATH}" >/dev/null 2>&1; then
    mount "${MOUNT_PATH}"
  fi

  [ "$(findmnt -n -M "${MOUNT_PATH}" -o UUID)" = "${uuid}" ] || fail "mounted filesystem UUID differs from the selected device"
  mkdir -p "${MOUNT_PATH}/data"
  chown "${DATA_DIR_OWNER}:${DATA_DIR_GROUP}" "${MOUNT_PATH}/data"
  chmod "${DATA_DIR_MODE}" "${MOUNT_PATH}/data"

  findmnt "${MOUNT_PATH}"
  findmnt -t btrfs
  df -Th "${MOUNT_PATH}"
  btrfs filesystem show "${MOUNT_PATH}" || true
  btrfs filesystem usage "${MOUNT_PATH}" || true
  grep "${MOUNT_PATH}" "${FSTAB}" || true
}

[ -f "${ENV_FILE}" ] || fail "missing ${ENV_FILE}"
. "${ENV_FILE}"

[ -n "${EXPECTED_VOLUME_ID}" ] && [[ "${EXPECTED_VOLUME_ID}" != __*__ ]] || fail "EXPECTED_VOLUME_ID is not configured"
[ -n "${EXPECTED_VOLUME_SIZE_GBS}" ] && [[ "${EXPECTED_VOLUME_SIZE_GBS}" != __*__ ]] || fail "EXPECTED_VOLUME_SIZE_GBS is not configured"
[ -n "${MOUNT_PATH}" ] && [[ "${MOUNT_PATH}" != __*__ ]] || fail "MOUNT_PATH is not configured"
[ "${MOUNT_OPTIONS}" = "compress=zstd:3,noatime" ] || fail "unexpected mount options: ${MOUNT_OPTIONS}"

echo "Starting Btrfs worker volume preparation at $(date -Is)"
install_tools
wait_for_attachment
device="$(select_device)"
inspect_and_prepare "${device}"
echo "Completed Btrfs worker volume preparation at $(date -Is)"

