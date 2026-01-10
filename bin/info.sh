#!/usr/bin/env bash

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_PATH="${SRC_DIR%/*}"
ENV_NAME="${1:-}"
shift || true

if [[ -z "$ENV_NAME" ]]; then
  echo "Usage: borg-run <env-name> [backup|prune] [options]"
  exit 64
fi

ENV_FILE="$CONFIG_PATH/env/${ENV_NAME}.env"
[[ -r "$ENV_FILE" ]] || { echo "Missing env: $ENV_FILE"; exit 66; }

# shellcheck disable=SC1090
source "$ENV_FILE"
# shellcheck disable=SC1090
source "$ENV_FILE"

# last line, always
exec borg "$@"