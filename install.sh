#!/usr/bin/env bash
set -Eeuo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYSTEMD_DIR="/etc/systemd/system"

echo "== Borg backup install =="

### 1. Verify borg is installed and reachable as root
if ! command -v borg >/dev/null 2>&1; then
  echo "borg not found in PATH." >&2
  echo "Install it first, e.g. run: sudo $SRC_DIR/borg-download.sh" >&2
  echo "Note: borg-download.sh needs uvx on PATH. If uvx was installed for your" >&2
  echo "user only (pipx/uv installer under \$HOME/.local/bin), 'sudo' likely won't" >&2
  echo "see it - either install uvx system-wide or run: sudo env PATH=\"\$PATH\" $SRC_DIR/borg-download.sh" >&2
  exit 1
fi

### 2. Link systemd templates
for unit in borg@.service borg@.timer borg-check@.service borg-check@.timer; do
  src="$SRC_DIR/systemd/$unit"
  dst="$SYSTEMD_DIR/$unit"

  if [[ -e "$dst" && ! -L "$dst" ]]; then
    echo "Tar backup av eksisterende $dst"
    mv -v "$dst" "$dst.bak.$(date +%s)"
  fi

  ln -sfv "$src" "$dst"
done

### 3. Reload systemd
systemctl daemon-reload

### 4. activating timere basert on env-files
echo
echo "-- activing borg-timere"

# set nullglob to avoid literal *.env if no files found
shopt -s nullglob

env_files=("$SRC_DIR/env/"*.env)
if [[ ${#env_files[@]} -eq 0 ]]; then
  echo "No env files found in $SRC_DIR/env/ - copy template/name.env there before installing." >&2
  exit 1
fi

for env in "${env_files[@]}"; do
  name="$(basename "$env" .env)"

  # Read the env file's TIMER setting (default hourly) in a subshell so
  # nothing it sets leaks into this script.
  timer_profile="$(
    TIMER=hourly
    # shellcheck disable=SC1090
    source "$env" >/dev/null
    echo "$TIMER"
  )"

  override_dir="$SYSTEMD_DIR/borg@$name.timer.d"
  override_file="$override_dir/override.conf"
  override_changed=false

  case "$timer_profile" in
  daily)
    override_conf='[Timer]
OnCalendar=
OnCalendar=daily'
    if ! cmp -s "$override_file" <(echo "$override_conf"); then
      echo " -> borg@$name.timer: installing daily override"
      mkdir -p "$override_dir"
      echo "$override_conf" >"$override_file"
      override_changed=true
    fi
    ;;
  hourly)
    if [[ -e "$override_file" ]]; then
      echo " -> borg@$name.timer: removing daily override (back to hourly)"
      rm -f "$override_file"
      rmdir --ignore-fail-on-non-empty "$override_dir"
      override_changed=true
    fi
    ;;
  *)
    echo "$env: unknown TIMER='$timer_profile' (use hourly or daily)" >&2
    exit 1
    ;;
  esac

  if [[ "$override_changed" == true ]]; then
    systemctl daemon-reload
  fi

  echo " -> borg@$name.timer"
  systemctl enable --now "borg@$name.timer"
  echo " -> borg-check@$name.timer"
  systemctl enable --now "borg-check@$name.timer"
done

# restore nullglob
shopt -u nullglob

echo
echo "Installation done. Status:"
systemctl list-timers 'borg@*' 'borg-check@*' --no-pager