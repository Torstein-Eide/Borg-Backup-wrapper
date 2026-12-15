#!/usr/bin/env bash
set -Eeuo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Must match WorkingDirectory/ExecStart in systemd/*.service
DEST_DIR="/etc/backup"

usage() {
  echo "Usage: $0 <ssh-host> [env-file...]" >&2
  echo "Copies this repo to $DEST_DIR on <ssh-host> and runs install.sh there." >&2
  echo "Each env-file is installed as $DEST_DIR/env/<basename>.env." >&2
  exit 1
}

[[ $# -ge 1 ]] || usage
host="$1"
shift

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/env"

for env in "$@"; do
  if [[ "$env" != *.env || ! -f "$env" ]]; then
    echo "Not an .env file: $env" >&2
    exit 1
  fi
  cp "$env" "$stage/env/"
done

echo "== Borg backup remote install on $host =="

### 1. Upload tracked files and env files to a private temp dir on the remote
mapfile -t files < <(git -C "$SRC_DIR" ls-files)

echo "-- uploading to $host"
remote_tmp="$(
  tar -cf - -C "$SRC_DIR" "${files[@]}" -C "$stage" env |
    ssh "$host" 'd="$(mktemp -d)" && cat >"$d/borg-backup.tar" && echo "$d"'
)"

### 2. Extract into DEST_DIR and run install.sh, as root (sudo if needed)
# -t gives sudo a tty for the password prompt.
echo "-- installing to $host:$DEST_DIR"
ssh -t "$host" "
  set -e
  if [ \"\$(id -u)\" -eq 0 ]; then sudo=; else sudo=sudo; fi
  trap 'rm -rf $remote_tmp' EXIT
  \$sudo mkdir -p $DEST_DIR
  \$sudo tar --no-same-owner -C $DEST_DIR -xf $remote_tmp/borg-backup.tar
  \$sudo chmod 700 $DEST_DIR/env
  \$sudo find $DEST_DIR/env -name '*.env' -exec chmod 600 {} +
  # borg-download.sh needs uvx on root's PATH
  if ! \$sudo sh -c 'command -v uvx' >/dev/null; then
    echo '-- installing uv to /usr/local/bin'
    curl -LsSf https://astral.sh/uv/install.sh |
      \$sudo env UV_INSTALL_DIR=/usr/local/bin UV_NO_MODIFY_PATH=1 sh
  fi
  if ! \$sudo sh -c 'command -v borg' >/dev/null; then
    \$sudo $DEST_DIR/borg-download.sh
  fi
  \$sudo $DEST_DIR/install.sh
"
