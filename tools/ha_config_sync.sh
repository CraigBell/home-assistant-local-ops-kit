#!/usr/bin/env bash
set -euo pipefail

HA_SSH_USER="${HA_SSH_USER:-root}"
HA_SSH_HOST="${HA_SSH_HOST:-homeassistant.local}"
HA_SSH_PORT="${HA_SSH_PORT:-22}"
HA_SSH_PASSWORD="${HA_SSH_PASSWORD:-}"
HA_CONFIG_PATH="${HA_CONFIG_PATH:-/config}"
HA_LOCAL_CONFIG_DIR="${HA_LOCAL_CONFIG_DIR:-./ha-config}"
HA_SSH_STRICT_HOST_KEY_CHECKING="${HA_SSH_STRICT_HOST_KEY_CHECKING:-accept-new}"
HA_SYNC_METHOD="${HA_SYNC_METHOD:-auto}"

usage() {
  cat <<EOF
Usage: tools/ha_config_sync.sh <pull|push|check|restart>

Required env for SSH access:
  HA_SSH_HOST (default: homeassistant.local)
Optional:
  HA_SSH_USER (default: root)
  HA_SSH_PORT (default: 22)
  HA_SSH_PASSWORD (optional; requires sshpass)
  HA_SSH_STRICT_HOST_KEY_CHECKING (default: accept-new)
  HA_SYNC_METHOD (auto|rsync|tar; default: auto)
  HA_CONFIG_PATH (default: /config)
  HA_LOCAL_CONFIG_DIR (default: ./ha-config)

Subcommands:
  pull    Sync remote HA config directory to local mirror
  push    Sync local mirror back to remote HA config directory
  check   Run 'ha core check' on HA host
  restart Run 'ha core restart' on HA host
EOF
}

require_bin() {
  local name="$1"
  if ! command -v "$name" >/dev/null 2>&1; then
    echo "Missing required binary: $name" >&2
    exit 1
  fi
}

ssh_target() {
  printf '%s@%s' "$HA_SSH_USER" "$HA_SSH_HOST"
}

using_password() {
  [[ -n "$HA_SSH_PASSWORD" ]]
}

rsync_ssh() {
  if using_password; then
    printf 'sshpass -e ssh -o StrictHostKeyChecking=%s -p %s' "$HA_SSH_STRICT_HOST_KEY_CHECKING" "$HA_SSH_PORT"
  else
    printf 'ssh -o StrictHostKeyChecking=%s -p %s' "$HA_SSH_STRICT_HOST_KEY_CHECKING" "$HA_SSH_PORT"
  fi
}

run_ssh() {
  if using_password; then
    SSHPASS="$HA_SSH_PASSWORD" sshpass -e ssh -o StrictHostKeyChecking="$HA_SSH_STRICT_HOST_KEY_CHECKING" -p "$HA_SSH_PORT" "$(ssh_target)" "$1"
  else
    ssh -o StrictHostKeyChecking="$HA_SSH_STRICT_HOST_KEY_CHECKING" -p "$HA_SSH_PORT" "$(ssh_target)" "$1"
  fi
}

cmd_pull() {
  mkdir -p "$HA_LOCAL_CONFIG_DIR"
  local method
  method="$(resolve_sync_method)"
  if [[ "$method" == "rsync" ]]; then
    if using_password; then
      export SSHPASS="$HA_SSH_PASSWORD"
    fi
    rsync -av --delete \
      -e "$(rsync_ssh)" \
      "$(ssh_target):${HA_CONFIG_PATH}/" \
      "${HA_LOCAL_CONFIG_DIR}/"
    return
  fi

  rm -rf "${HA_LOCAL_CONFIG_DIR:?}/"*
  run_ssh "cd '${HA_CONFIG_PATH}' && tar -cf - ." | tar -xf - -C "$HA_LOCAL_CONFIG_DIR"
}

cmd_push() {
  if [[ ! -d "$HA_LOCAL_CONFIG_DIR" ]]; then
    echo "Local config dir not found: $HA_LOCAL_CONFIG_DIR" >&2
    exit 1
  fi

  local method
  method="$(resolve_sync_method)"
  if [[ "$method" == "rsync" ]]; then
    if using_password; then
      export SSHPASS="$HA_SSH_PASSWORD"
    fi
    rsync -av --delete \
      -e "$(rsync_ssh)" \
      "${HA_LOCAL_CONFIG_DIR}/" \
      "$(ssh_target):${HA_CONFIG_PATH}/"
    return
  fi

  tar -cf - -C "$HA_LOCAL_CONFIG_DIR" . | run_ssh "mkdir -p '${HA_CONFIG_PATH}' && cd '${HA_CONFIG_PATH}' && tar -xf -"
}

cmd_check() {
  run_ssh "ha core check"
}

cmd_restart() {
  run_ssh "ha core restart"
}

main() {
  require_bin ssh
  require_bin tar
  if using_password; then
    require_bin sshpass
  fi

  local action="${1:-}"
  case "$action" in
    pull) cmd_pull ;;
    push) cmd_push ;;
    check) cmd_check ;;
    restart) cmd_restart ;;
    -h|--help|help|"") usage ;;
    *)
      echo "Unknown action: $action" >&2
      usage
      exit 1
      ;;
  esac
}

remote_has_rsync() {
  run_ssh "command -v rsync >/dev/null 2>&1"
}

resolve_sync_method() {
  case "$HA_SYNC_METHOD" in
    rsync)
      require_bin rsync
      if ! remote_has_rsync; then
        echo "Remote host does not have rsync installed." >&2
        exit 1
      fi
      echo "rsync"
      ;;
    tar)
      echo "tar"
      ;;
    auto)
      if command -v rsync >/dev/null 2>&1 && remote_has_rsync; then
        echo "rsync"
      else
        echo "tar"
      fi
      ;;
    *)
      echo "Invalid HA_SYNC_METHOD: $HA_SYNC_METHOD (use auto|rsync|tar)" >&2
      exit 1
      ;;
  esac
}

main "$@"
