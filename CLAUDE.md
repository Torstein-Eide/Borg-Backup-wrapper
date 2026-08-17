# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A small Bash toolset for running [BorgBackup](https://borgbackup.readthedocs.io/en/stable/) jobs via per-host `.env` files, driven by systemd timers. There is no build system, package manager, or test suite — this is pure shell.

## Running / testing changes

- Run a backup+prune for a given env manually: `bin/borg-run <env-name>` (defaults to both backup and prune if neither is passed).
- Run only one phase: `bin/borg-run <env-name> backup` or `bin/borg-run <env-name> prune`.
- Flags: `-v`/`-d`/`--debug`/`--verbose`/`-i`/`--info` all enable verbose logging (`log_verbose`) and are passed through to `borg`; `--progress` is passed through to `borg`; unrecognized args are forwarded to `borg create` as extra arguments.
- There's no test harness — validate shell changes with `bash -n bin/borg-run` (syntax check) and `shellcheck bin/borg-run` if available, then do a manual dry run against a scratch env file pointed at a throwaway/local Borg repo.
- Since this only runs meaningfully as root against real filesystem paths (`/etc`, `/root`, `/home`, `/boot` by default) and a real Borg repo, prefer testing by pointing `BORG_REPO` in a copy of an env file at a local scratch directory rather than running against a production repo.

## Architecture

- `bin/borg-run` — the only real logic. It sources `env/<name>.env`, then defines `perform_backup` (borg create) and `perform_prune` (borg prune + borg compact), a healthcheck pinger, and dual logging modes (syslog-priority-prefixed log lines when run under systemd, detected via `$INVOCATION_ID`; ANSI-colored plain lines otherwise).
  - Exit code is the max of the backup and prune/compact exit codes; `>= 2` is treated as a hard error, `1` as warnings-only.
  - If `HC_URL` is set in the env file, a healthcheck ping is sent to `$HC_URL/$code` at the end, with the systemd journal for that invocation attached as the request body (via `journalctl _SYSTEMD_INVOCATION_ID=...`) when running under systemd.
- `bin/info.sh` — thin wrapper that sources an env file and execs `borg "$@"` directly (e.g. for `borg info`/`borg list` against a named repo without duplicating env setup).
- `env/*.env` — per-host config, gitignored (`env/*.env`) so real repo URLs/passphrases/healthcheck URLs aren't committed. Copy `template/name.env` to create a new one. Key variables: `BORG_REPO`, `HC_URL`, optional `BORG_PASSPHRASE`, `include=(...)` array of paths to back up, optional `exclude=(...)` array and/or `exclude_file` (template sets `common_dir` and points `exclude_file` at `borg-exclude.txt` via it), optional `one_file_system=false` to disable `--one-file-system` on `borg create` (defaults to true — safe by default since it only stops crossing into a filesystem mounted *underneath* an include path, not the include path itself), and prune retention overrides `keep_hourly`/`keep_daily`/`keep_weekly`/`keep_monthly`/`keep_yearly`.
- `systemd/borg@.service` + `borg@.timer` — templated units (`%i` = env name) that run `bin/borg-run %i` hourly with randomized delay. `install.sh` symlinks these into `/etc/systemd/system`, reloads systemd, and enables `borg@<name>.timer` for every file in `env/*.env`.
- `borg-exclude.txt` — shared exclude-pattern list referenced by env files via `exclude_file`.

## Known inconsistency

The README describes a `bin/borg-common.sh` containing shared backup/prune logic that `bin/borg-run` sources — that file does not exist in this repo. All logic currently lives directly in `bin/borg-run`. If asked to "extract shared logic" or similar, check whether the user wants this split created for real, since the README already documents it as if it exists.

## Fixed bugs (previously present, now resolved)

- `bin/borg-run` `add_prefix()` used to bake literal single-quote characters into each `ARGUMENTS` string, which combined with unquoted expansion made every `exclude=(...)` entry a silent no-op. Fixed by emitting the flag and value as separate array entries and quoting all array expansions (`"${verbose[@]}"`, `"${ARGUMENTS[@]}"`, `"${include[@]}"`) in `perform_backup`.
- Leftover debug `echo "$@"` lines in the arg-parsing loop were removed.
- `-i`/`--info` now correctly enables `VERBOSE_LOG` (previously only `-v`/`-d`/`--debug`/`--verbose` did, despite `-i`/`--info` being documented in the help text and accepted by the arg parser).
- `template/name.env` now sets `common_dir="/etc/backup"` up front (matching what real deployed env files already do) so `exclude_file=$common_dir/borg-exclude.txt` doesn't hit `set -u`'s "unbound variable" abort on a freshly copied env file. `SCRIPT_NAME` is deliberately not set in the template — `bin/borg-run` already computes it before sourcing the env file, so re-exporting it there is redundant (some deployed env files do this anyway; harmless but unnecessary).
- `bin/info.sh` used to source the env file twice in a row for no reason — removed the duplicate.
- `.gitignore` used to have `*/.env` (only matches a file literally named `.env`), which never matched `env/myhost.env` — real per-host env files weren't actually protected from accidental commits. Fixed to `env/*.env`.

- `borg create` now supports `--one-file-system`, defaulted **on** via `one_file_system` (opt out per env with `one_file_system=false`). Initially this was made opt-in out of concern for `odin.env`'s several separate `/volum1`, `/volum2` mounts, but `--one-file-system` only restricts crossing into a filesystem mounted *underneath* a given source path — it doesn't exclude a path that's itself listed directly in `include=(...)`, even if that path is a separate mount. So it's safe as an on-by-default protection against accidentally sweeping up something mounted under an include path (e.g. an NFS share under `/home`).

## Still open

- No `borg check` (integrity verification) is run anywhere in this toolset.
- No append-only / restricted-delete setup — the same credentials used for `borg create` can also `prune`/`compact`/delete the whole repository. This is an architecture decision (SSH identity/repo-hosting setup), not a script-only fix.
