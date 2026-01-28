#!/usr/bin/env bash
set -euo pipefail

STATE_DIR="/var/lib/mqtt_quick"
STATE_FILE="${STATE_DIR}/state.env"

log() { echo "[mqtt_quick] $*"; }

usage() {
  cat <<'EOF'
Usage:
  sudo ./mqtt_quick.sh install
  sudo ./mqtt_quick.sh uninstall
  sudo ./mqtt_quick.sh status
  sudo ./mqtt_quick.sh start
  sudo ./mqtt_quick.sh stop
  sudo ./mqtt_quick.sh test
EOF
}

require_root() {
  if [[ "${EUID:-$(id -u)}" -ne 0 ]]; then
    echo "This script must be run as root (use sudo)." >&2
    exit 1
  fi
}

require_ubuntu() {
  if [[ ! -r /etc/os-release ]]; then
    echo "Cannot detect OS (/etc/os-release missing)." >&2
    exit 1
  fi
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ "${ID:-}" != "ubuntu" ]]; then
    echo "Unsupported OS. This script is for Ubuntu only. Detected: ${ID:-unknown}" >&2
    exit 1
  fi
}

is_installed() {
  dpkg -s "$1" >/dev/null 2>&1
}

svc_exists() {
  systemctl list-unit-files 2>/dev/null | awk '{print $1}' | grep -qx "mosquitto.service"
}

svc_is_enabled() {
  systemctl is-enabled mosquitto >/dev/null 2>&1
}

svc_is_active() {
  systemctl is-active mosquitto >/dev/null 2>&1
}

write_state_if_missing() {
  if [[ -f "$STATE_FILE" ]]; then
    log "State already exists: $STATE_FILE"
    return 0
  fi

  mkdir -p "$STATE_DIR"
  local mosq_pre=0 clients_pre=0 svc_enabled_pre=0

  if is_installed mosquitto; then mosq_pre=1; fi
  if is_installed mosquitto-clients; then clients_pre=1; fi
  if svc_is_enabled; then svc_enabled_pre=1; fi

  cat >"$STATE_FILE" <<EOF
# mqtt_quick state (KEY=VALUE)
MOSQUITTO_PREINSTALLED=${mosq_pre}
CLIENTS_PREINSTALLED=${clients_pre}
SERVICE_ENABLED_PRE=${svc_enabled_pre}
EOF

  chmod 600 "$STATE_FILE"
  log "Saved state: $STATE_FILE"
}

load_state() {
  if [[ ! -f "$STATE_FILE" ]]; then
    return 1
  fi
  # shellcheck disable=SC1090
  . "$STATE_FILE"
  return 0
}

show_port_1883() {
  if command -v ss >/dev/null 2>&1; then
    ss -lntp 2>/dev/null | grep -E '(:1883\s)' || true
  else
    log "ss not available; skipping port check"
  fi
}

install() {
  require_root
  require_ubuntu

  write_state_if_missing

  log "Installing packages (apt): mosquitto, mosquitto-clients"
  apt-get update -y
  apt-get install -y mosquitto mosquitto-clients

  log "Enabling and starting mosquitto (on boot)"
  systemctl enable mosquitto
  systemctl start mosquitto

  log "Verifying service"
  if svc_is_active; then
    log "mosquitto is ACTIVE"
  else
    log "mosquitto is NOT active (check: sudo systemctl status mosquitto)"
    exit 1
  fi

  show_port_1883
  log "Done."
}

status_cmd() {
  require_ubuntu

  log "Service status:"
  systemctl status mosquitto --no-pager -l || true

  if systemctl is-enabled mosquitto >/dev/null 2>&1; then
    log "Boot: ENABLED"
  else
    log "Boot: NOT enabled (or unit missing)"
  fi

  if systemctl is-active mosquitto >/dev/null 2>&1; then
    log "Runtime: ACTIVE"
  else
    log "Runtime: NOT active (or unit missing)"
  fi

  log "Port 1883:"
  show_port_1883
}

test_cmd() {
  require_ubuntu

  if ! command -v mosquitto_sub >/dev/null 2>&1 || ! command -v mosquitto_pub >/dev/null 2>&1; then
    echo "mosquitto-clients not found. Run: sudo ./mqtt_quick.sh install" >&2
    exit 1
  fi

  if ! svc_is_active; then
    echo "mosquitto is not running. Run: sudo ./mqtt_quick.sh install" >&2
    exit 1
  fi

  local topic="test/quick"
  local msg="hello"
  local tmp
  tmp="$(mktemp /tmp/mqtt_quick_test.XXXXXX)"

  log "Test: subscribing (timeout 3s) to ${topic}, then publishing '${msg}'"
  # -C 1 exits after 1 message; timeout prevents hanging
  ( timeout 3 mosquitto_sub -t "$topic" -C 1 >"$tmp" 2>/dev/null || true ) &
  local sub_pid=$!

  # small delay so subscriber is ready
  sleep 0.2
  mosquitto_pub -t "$topic" -m "$msg"

  # wait without failing script if timeout happens
  wait "$sub_pid" || true

  if grep -qx "$msg" "$tmp"; then
    log "PASS: received '$msg'"
    rm -f "$tmp"
    exit 0
  else
    log "FAIL: did not receive message"
    log "Tip: run 'sudo ./mqtt_quick.sh status' and retry."
    rm -f "$tmp"
    exit 2
  fi
}

uninstall() {
  require_root
  require_ubuntu

  if ! load_state; then
    log "State not found ($STATE_FILE)."
    log "For safety, I will NOT remove packages without state."
    log "I can stop the service if it exists."
    systemctl stop mosquitto >/dev/null 2>&1 || true
    exit 1
  fi

  log "Stopping mosquitto (if running)"
  systemctl stop mosquitto >/dev/null 2>&1 || true

  # Restore boot enablement only if we changed it
  if [[ "${SERVICE_ENABLED_PRE:-0}" -eq 0 ]]; then
    log "Disabling mosquitto on boot (it was not enabled before)"
    systemctl disable mosquitto >/dev/null 2>&1 || true
  else
    log "Keeping mosquitto enabled on boot (it was enabled before)"
  fi

  # Remove only what the script installed
  pkgs_to_remove=()
  if [[ "${MOSQUITTO_PREINSTALLED:-0}" -eq 0 ]]; then
    pkgs_to_remove+=("mosquitto")
  fi
  if [[ "${CLIENTS_PREINSTALLED:-0}" -eq 0 ]]; then
    pkgs_to_remove+=("mosquitto-clients")
  fi

  if (( ${#pkgs_to_remove[@]} > 0 )); then
    log "Removing packages installed by this script: ${pkgs_to_remove[*]}"
    apt-get remove --purge -y "${pkgs_to_remove[@]}"
    apt-get autoremove --purge -y
  else
    log "No packages to remove (they were preinstalled before this script)."
  fi

  rm -rf "$STATE_DIR"
  log "Removed state dir: $STATE_DIR"
  log "Done."
}

stop_cmd() {
  require_root
  require_ubuntu

  if ! svc_exists; then
    log "mosquitto.service not found (is mosquitto installed?)"
    exit 1
  fi

  if svc_is_active; then
    log "Stopping mosquitto"
    systemctl stop mosquitto >/dev/null 2>&1 || true
  else
    log "mosquitto is already stopped"
  fi

  log "Runtime status:"
  if svc_is_active; then
    log "Runtime: ACTIVE (stop may have failed; check: sudo systemctl status mosquitto)"
    exit 1
  else
    log "Runtime: NOT active"
  fi

  log "Port 1883:"
  show_port_1883
}

start_cmd() {
  require_root
  require_ubuntu

  if ! svc_exists; then
    log "mosquitto.service not found (is mosquitto installed?)"
    exit 1
  fi

  # "Como estaba on boot": si está ENABLED, lo levantamos (igual que al boot).
  # Si está DISABLED, no lo forzamos a iniciar (porque en boot tampoco iniciaría).
  if svc_is_enabled; then
    log "Starting mosquitto (boot is ENABLED)"
    systemctl start mosquitto >/dev/null 2>&1 || true
  else
    log "Boot is NOT enabled for mosquitto; not starting (matches boot behavior)."
    log "Tip: enable it with: sudo systemctl enable mosquitto"
    exit 1
  fi

  log "Runtime status:"
  if svc_is_active; then
    log "Runtime: ACTIVE"
  else
    log "Runtime: NOT active (check: sudo systemctl status mosquitto)"
    exit 1
  fi

  log "Port 1883:"
  show_port_1883
}



main() {
  local cmd="${1:-}"
  case "$cmd" in
    install)   install ;;
    uninstall) uninstall ;;
    status)    status_cmd ;;
    stop)      stop_cmd ;;
    test)      test_cmd ;;
    start)     start_cmd ;;
    *) usage; exit 2 ;;
  esac
}

main "$@"
