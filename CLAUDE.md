# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A small Bash toolset for running [BorgBackup](https://borgbackup.readthedocs.io/en/stable/) jobs via per-host `.env` files, driven by systemd timers. There is no build system, package manager, or test suite — this is pure shell.

## Running / testing changes

- Run a backup+prune for a given env manually: `bin/borg-run <env-name>` (defaults to both backup and prune if neither is passed).
- Run only one phase: `bin/borg-run <env-name> backup` or `bin/borg-run <env-name> prune`.
- Flags: `-v`/`-d`/`--debug`/`--verbose`/`--info` enable verbose logging (passed through to `borg` and enable `log_verbose`); `--progress` is passed through to `borg`; unrecognized args are forwarded to `borg create` as extra arguments.
- There's no test harness — validate shell changes with `bash -n bin/borg-run` (syntax check) and `shellcheck bin/borg-run` if available, then do a manual dry run against a scratch env file pointed at a throwaway/local Borg repo.
- Since this only runs meaningfully as root against real filesystem paths (`/etc`, `/root`, `/home`, `/boot` by default) and a real Borg repo, prefer testing by pointing `BORG_REPO` in a copy of an env file at a local scratch directory rather than running against a production repo.

## Architecture

- `bin/borg-run` — the only real logic. It sources `env/<name>.env`, then defines `perform_backup` (borg create) and `perform_prune` (borg prune + borg compact), a healthcheck pinger, and dual logging modes (syslog-priority-prefixed log lines when run under systemd, detected via `$INVOCATION_ID`; ANSI-colored plain lines otherwise).
  - Exit code is the max of the backup and prune/compact exit codes; `>= 2` is treated as a hard error, `1` as warnings-only.
  - If `HC_URL` is set in the env file, a healthcheck ping is sent to `$HC_URL/$code` at the end, with the systemd journal for that invocation attached as the request body (via `journalctl _SYSTEMD_INVOCATION_ID=...`) when running under systemd.
- `bin/info.sh` — thin wrapper that sources an env file and execs `borg "$@"` directly (e.g. for `borg info`/`borg list` against a named repo without duplicating env setup). Note: it currently sources the env file twice — likely a copy-paste bug, not intentional.
- `env/*.env` — per-host config, gitignored (`*/.env` — see caveat below) so real repo URLs/passphrases/healthcheck URLs aren't committed. Copy `template/name.env` to create a new one. Key variables: `BORG_REPO`, `HC_URL`, optional `BORG_PASSPHRASE`, `include=(...)` array of paths to back up, optional `exclude=(...)` array and/or `exclude_file` (defaults to `borg-exclude.txt` via `$common_dir`), and prune retention overrides `keep_hourly`/`keep_daily`/`keep_weekly`/`keep_monthly`/`keep_yearly`.
  - Caveat: `.gitignore` has `*/.env` (matches a file literally named `.env` inside any directory), not `env/*.env`. Files like `env/myhost.env` are not excluded by that pattern and would need to be added carefully or the gitignore pattern fixed if per-host secrets are meant to stay untracked.
- `systemd/borg@.service` + `borg@.timer` — templated units (`%i` = env name) that run `bin/borg-run %i` hourly with randomized delay. `install.sh` symlinks these into `/etc/systemd/system`, reloads systemd, and enables `borg@<name>.timer` for every file in `env/*.env`.
- `borg-exclude.txt` — shared exclude-pattern list referenced by env files via `exclude_file`.

## Known inconsistency

The README describes a `bin/borg-common.sh` containing shared backup/prune logic that `bin/borg-run` sources — that file does not exist in this repo. All logic currently lives directly in `bin/borg-run`. If asked to "extract shared logic" or similar, check whether the user wants this split created for real, since the README already documents it as if it exists.
