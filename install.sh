#!/usr/bin/env bash
set -Eeuo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYSTEMD_DIR="/etc/systemd/system"

echo "== Borg backup install =="

### 2. Link systemd templates
for unit in borg@.service borg@.timer; do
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

for env in "$SRC_DIR/env/"*.env; do
  name="$(basename "$env" .env)"
  echo " -> borg@$name.timer"
  systemctl enable --now "borg@$name.timer"
done

# restore nullglob
shopt -u nullglob

echo
echo "Installation done. Status:"
systemctl list-timers 'borg@*' --no-pager