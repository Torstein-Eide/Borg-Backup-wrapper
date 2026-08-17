#!/usr/bin/env bash
set -euo pipefail

REPO="borgbackup/borg"
FILTER="borg-linux-glibc235-x86_64-gh$"
INSTALL_DIR="/usr/local/bin"
TMPDIR="$(mktemp -d)"

cleanup() {
  rm -rf "$TMPDIR"
}
trap cleanup EXIT

if [[ $EUID -ne 0 ]]; then
  echo "Must run as root (installs to $INSTALL_DIR)" >&2
  exit 1
fi

echo "Fetching latest borg release..."

cd "$TMPDIR"

# Download assets
if ! uvx lastversion "$REPO" \
  --assets \
  --filter "$FILTER" \
  --download; then
  echo "[Error] failed to download" >&2
  exit 2
fi

# Select only the plain binary (not .tgz, not a checksum file)
shopt -s nullglob
matches=(borg-*glibc235-x86_64-gh)
shopt -u nullglob
BIN_FILE="${matches[0]:-}"

if [[ -z "$BIN_FILE" ]]; then
  echo "Expected binary not found" >&2
  ls -l
  exit 1
fi

echo "Installing $BIN_FILE -> $INSTALL_DIR/borg"

chmod +x "$BIN_FILE"
install -m 0755 "$BIN_FILE" "$INSTALL_DIR/borg"

echo "Installed:"
"$INSTALL_DIR/borg" --version
