#!/usr/bin/env bash
set -Eeuo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYSTEMD_DIR="/etc/systemd/system"

echo "== Borg backup uninstall =="

### 1. Disable and stop timers for each env
shopt -s nullglob

env_files=("$SRC_DIR/env/"*.env)
if [[ ${#env_files[@]} -eq 0 ]]; then
  echo "No env files found in $SRC_DIR/env/ - skipping timer disable."
else
  echo "-- disabling borg-timere"
  for env in "${env_files[@]}"; do
    name="$(basename "$env" .env)"
    echo " -> borg@$name.timer"
    systemctl disable --now "borg@$name.timer" 2>/dev/null || true
    echo " -> borg-check@$name.timer"
    systemctl disable --now "borg-check@$name.timer" 2>/dev/null || true

    override_dir="$SYSTEMD_DIR/borg@$name.timer.d"
    override_file="$override_dir/override.conf"
    if [[ -e "$override_file" ]]; then
      echo " -> removing $override_file"
      rm -f "$override_file"
      rmdir --ignore-fail-on-non-empty "$override_dir"
    fi
  done
fi

shopt -u nullglob

### 2. Remove symlinked systemd templates
echo
echo "-- removing systemd unit symlinks"
for unit in borg@.service borg@.timer borg-check@.service borg-check@.timer; do
  dst="$SYSTEMD_DIR/$unit"

  if [[ -L "$dst" ]]; then
    echo " -> removing $dst"
    rm -v "$dst"
  elif [[ -e "$dst" ]]; then
    echo " -> $dst exists but is not a symlink, leaving it in place"
  fi
done

### 3. Reload systemd
systemctl daemon-reload

echo
echo "Uninstall done. Env files under $SRC_DIR/env/ were left untouched."
