# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A small Bash toolset for running [BorgBackup](https://borgbackup.readthedocs.io/en/stable/) jobs via per-host `.env` files, driven by systemd timers. There is no build system, package manager, or test suite — this is pure shell. See README.md for setup/usage.

## Validating changes

There's no test harness. Validate shell changes with `bash -n <script>` (syntax check) and `shellcheck <script>`, then do a manual dry run against a scratch env file pointed at a throwaway/local Borg repo — this only runs meaningfully as root against real filesystem paths and a real Borg repo, so avoid testing against a production `BORG_REPO`.

## Architecture notes

- All real logic lives inline in `bin/borg-run` (sourcing the env file, `perform_backup`, `perform_prune`, the healthcheck pinger, dual logging modes). It is not split into a separate library file — see "Known inconsistency" below.
- Array expansions passed to `borg` (`verbose`, `ARGUMENTS`, `include`) must stay quoted (`"${arr[@]}"`) in every `local -a cmd=(...)` block. This was previously a live bug (see git history) — any new borg-invoking block added here needs the same quoting.
- `perform_backup`'s exit code handling exits early (`exit $backup_exit`) on `>= 2`, but `perform_prune` does not — it always runs `compact` and lets the caller compute the combined `global_exit`. Keep that asymmetry in mind if restructuring either function.
- Logging mode (syslog-priority-prefixed vs. ANSI-colored) is selected once via `$INVOCATION_ID` (set by systemd) at the top of `bin/borg-run`; both branches must define the same `log_*` function names.
- Env files are plain sourced Bash, not a fixed schema — `bin/borg-run` runs under `set -u`, so any variable referenced with `$foo` (not `${foo:-default}` or `${foo+x}`) must be guaranteed set by every env file, including the template.
- `bin/borg-run <env> check` runs `borg check` and is intentionally excluded from the "no mode given -> backup+prune" default and from `borg@.timer` (hourly) — it's meant to run only via `borg-check@.timer`, a separate low-frequency timer (`systemd/borg-check@.timer`, fixed calendar anchors on Jan 25 / Jul 25). If adding another mode to `bin/borg-run`, check whether it belongs in the "run both if nothing specified" fallback the same way `check` deliberately doesn't.

## Known inconsistency

The README describes a `bin/borg-common.sh` containing shared backup/prune logic that `bin/borg-run` sources — that file does not exist in this repo. All logic currently lives directly in `bin/borg-run`. If asked to "extract shared logic" or similar, check whether the user wants this split created for real, since the README already documents it as if it exists.
