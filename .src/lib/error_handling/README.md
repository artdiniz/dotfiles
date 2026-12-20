# Error Capture Architecture

How errors propagate from a failing command up to a formatted stack trace, and how subprocess helpers mutate caller variables.

## Components

| File | Role |
|------|------|
| `programs/.dotfiles/files/dotfiles` | `#!/bin/sh` launcher — picks newest `bash` (auto-upgrading 3.2 -> 5) or falls back to POSIX `sh`, exports `BASH_ENV`, supports `--help` and opt-in `--run` dispatch for declarative `files_{link,copy,modify}.sh` scripts (default is raw echo preview), cleans up & flushes leftovers at root |
| `.src/lib/error_handling/_run_@.sh` | Pure POSIX strict mode (`set -eu`) + `_run_loose` / `_run_strict`; loads `_run_bash.sh` when `$BASH_VERSION` is set |
| `.src/lib/error_handling/_run_bash.sh` | Tiny Bash enhancement adapter (`set -Eo pipefail`, `# shellcheck shell=bash`) |
| `.src/lib/error_handling/_trap_@.sh` | Pure POSIX `INT`/`HUP` traps, real-PID detection, and "children append, root prints" formatter; loads `_trap_bash.sh` when `$BASH_VERSION` is set |
| `.src/lib/error_handling/_trap_bash.sh` | Tiny Bash enhancement adapter (`ERR` trap, `BASH_SOURCE`/`BASH_LINENO` stack walker, Bash 4+ `EXIT` trap + `exit()` override, `# shellcheck shell=bash`) |
| `.src/lib/error_handling/_throw.sh` | Pure POSIX manual error throwing (`_throw 1 "message"`) |
| `.src/lib/infra/_source.sh` | Pure POSIX wrapper for standalone scripts; forwards caller vars in via `(POSIXLY_CORRECT=1; set)` + `export -p`, appends caller frames on crash, applies `_export` mutations on exit 0 |
| `.src/lib/infra/_export.sh` | Pure POSIX helper that sets a variable locally via single-quoted `eval` and writes `_export name value` back to the `_source` caller via `_DOTFILES_CALLER_OUT_FILE` |

## Shared state

| Name | Type | Purpose |
|------|------|---------|
| `_DOTFILES_ROOT_PID` | exported var | PID of the root `bash` process (set on root startup) |
| `_TRAP_ERROR_FILE` | exported file path | Raw stack frames (`pid\|exit code N at script:line`), oldest/deepest first |
| `${_TRAP_ERROR_FILE}.msg` | companion file | Custom error message from `_throw`, overrides `[UNCAUGHT ERROR]` across processes |
| `_trap_err_handled` | per-process var | Guards against double-handling `ERR` within a single process |
| `_trap_suppress_source_return` | per-process var | Suppresses duplicate `ERR` at `return "$_src_exit"` when `_source` already handled a failure |
| `_trap_exit_intentional` | per-process var | On Bash 4+, distinguishes explicit `exit N` from `set -u` failures in `EXIT` trap |
| `_throw_error_message` | per-process var | Raw message from `_throw`, persisted to `${_TRAP_ERROR_FILE}.msg` when `_trap_err` fires |
| `_DOTFILES_BASELINE_VARS` | per-process var | Space-separated snapshot of baseline `(POSIXLY_CORRECT=1; set)` variable names captured via `_source_init_baseline_vars` before sourcing `_DOTFILES_CALLER_OUT_FILE` |
| `_DOTFILES_CALLER_VARS_FILE` | per-call exported var | Single `mktemp` transport file path passed from `_source` to child (input caller vars in; `_export` `name=value` mutations out), moved & unset in `.dotfiles_env.sh` |
| `_DOTFILES_CALLER_OUT_FILE` | per-process unexported var | Holds `_DOTFILES_CALLER_VARS_FILE` inside a `_source` child after loading & deleting the input file, keeping plain child scripts isolated and letting `_export` write back up |

## Runtime selection & progressive enhancement

`programs/.dotfiles/files/dotfiles` searches for the newest installed `bash`:
1. `/opt/homebrew/bin/bash`
2. `/usr/local/bin/bash`
3. `command -v bash`
4. `/bin/bash`

Because `.shellcheckrc` defaults to `shell=sh`, the core runtime stays 100% POSIX `sh` and loads only two tiny `# shellcheck shell=bash` enhancement adapters (`_run_bash.sh`, `_trap_bash.sh`) when `$BASH_VERSION` is set.

`programs/.dotfiles/files/dotfiles` selects the runtime in order:
1. `_DOTFILES_SHELL` (if set and executable — used by the test matrix)
2. `/opt/homebrew/bin/bash`, `/usr/local/bin/bash`, `command -v bash`, `/bin/bash`
3. `command -v sh`, `/bin/sh` (POSIX fallback via `-c '. "$DOTFILES_ENV_FILE"; . "$0"'`)

- **POSIX `sh` fallback (`dash`/`ash`):** Uses `set -eu`, `INT`/`HUP` traps, `_trap_sh_exit` `EXIT` fallback (flushes `_throw` frames and invokes `_onexit` without flagging intentional `exit N`), real-PID detection via `sh -c 'ps -o ppid= -p "$PPID"'`, `_source` via `(POSIXLY_CORRECT=1; set)`, and `_export`.
- **Stock macOS (Bash 3.2):** Progressively enables `set -Eo pipefail`, `ERR` trap, and `BASH_SOURCE`/`BASH_LINENO` stack traces (top-level & call-site lines exact; dot-sourced function bodies report function definition line). Skips global `EXIT` trap to avoid Bash 3.2's `set -u` + `EXIT` exit-0 bug (`set -u` exits `1` cleanly with Bash stderr).
- **Ubuntu / macOS + Homebrew (Bash 4+/5+):** Automatically upgrades to exact inside-function line numbers and enables the `EXIT` trap + `exit()` override so `set -u` unbound variables also format into `[UNCAUGHT ERROR]`.

## Local multi-shell test environment

To test all 3 runtime tiers locally without installing shells globally:

```sh
./.src/test.sh                                         # ensures local bash 5.2.37 & dash 0.5.12 exist, then runs shellcheck, error-handling suite, and view tests across all shells
./.src/test_setup.sh                                   # standalone idempotent setup (--force to rebuild)
./.src/lib/error_handling/error_handling.test.sh --all # error-handling suite only
```

Pass `--force-setup` to `.src/test.sh` to rebuild local shells, `--skip-setup` to skip setup, or `--shell /path/to/sh` to `error_handling.test.sh` to run against a single shell.

## Call-stack file format

Each line is tagged with the pushing shell's `$$` so `$()` subshells (which share `$$` with their parent) never cause duplicate caller frames in root:

```
pid|exit code N at /path/to/script.sh:line
```

- `_trap_err` appends the failing process's frames (deepest first).
- `_source` appends the parent caller's frames only if `$_TRAP_ERROR_FILE` became non-empty during the child run.
- `_print_call_stack` (run only at root) strips `pid|`, counts down `|k| ... |1|`, adds header (`[ERROR] ...` or `[UNCAUGHT ERROR]`) and `|@| exit code N`, then truncates `$_TRAP_ERROR_FILE`.

## Lifecycle

```mermaid
flowchart TD
    Start(["User runs script.sh"]) --> Shebang["#!/usr/bin/env dotfiles"]
    Shebang --> Interp["dotfiles launcher (#!/bin/sh)"]
    Interp --> PickBash["Pick newest bash (Homebrew -> PATH -> /bin/bash)"]
    PickBash --> IsRoot{"_TRAP_ERROR_FILE set?"}
    IsRoot -->|no| InitRoot["Create _TRAP_ERROR_FILE<br/>Register root cleanup trap<br/>Export BASH_ENV"]
    IsRoot -->|yes| ExecChild["exec bash script.sh"]
    InitRoot --> RunRoot["bash executes script.sh directly<br/>(BASH_ENV sources .dotfiles_env.sh)"]
    RunRoot --> Flush["On exit: flush leftover frames if any<br/>Remove _TRAP_ERROR_FILE & .msg"]
```

## Error path: "children append, root prints"

```mermaid
sequenceDiagram
    participant Root as parent.sh (root)
    participant Wrap as _source wrapper
    participant Child as child.sh (subprocess)
    participant File as _TRAP_ERROR_FILE
    participant Out as stderr

    Root->>Wrap: _confirm / child
    Wrap->>Child: _DOTFILES_CALLER_VARS_FILE=... child.sh
    Child->>Child: command fails (set -Eeuo pipefail)
    Child->>File: _trap_err appends "child_pid|exit code 1 at child.sh:17"
    Note over Child: not root -> does not print
    Child-->>Wrap: exit 1
    Wrap->>File: non-empty -> append "root_pid|exit code 1 at parent.sh:42"
    Wrap->>Wrap: set _trap_suppress_source_return=1
    Wrap->>Out: is root -> _print_call_stack + truncate file
    Wrap-->>Root: return 1
    Root->>Root: set -e triggers ERR (BASH_COMMAND == return "$_src_exit")
    Root->>Root: _trap_err suppresses duplicate print -> exit 1
```

## Intentional non-zero exit vs real crash

- **Explicit `exit N` / `return N`** (`_confirm` answering "n", `_is_macos` returning `121`, `_is_ubuntu` returning `122`):
  - `ERR` trap **never** fires on explicit `exit N` or `return N`, so `$_TRAP_ERROR_FILE` stays empty.
  - `_source` sees `$_src_exit != 0` with an empty `$_TRAP_ERROR_FILE` -> skips stack append and returns `N` silently.
  - `if _confirm ...; then` takes the `else` branch with zero stderr noise.
- **Real crash inside child** (`/dev/tty` missing, syntax/command error, `_throw`):
  - `ERR` fires inside child -> appends frame to `$_TRAP_ERROR_FILE` -> non-empty at `_source` boundary -> prints full stack even if called inside `if`.

## Caller-scope variables (`_DOTFILES_CALLER_VARS_FILE` & `_export`)

```mermaid
sequenceDiagram
    participant Caller as caller.sh
    participant Wrap as _source wrapper
    participant Env as .dotfiles_env.sh
    participant Child as _prompt_and_confirm.sh

    Caller->>Wrap: _prompt_and_confirm "Name:" _user_name
    Note over Wrap: Single-pass (POSIXLY_CORRECT=1; export -p; set) | awk<br/>filters out baseline + exported vars into mktemp _DOTFILES_CALLER_VARS_FILE
    Wrap->>Env: launch child with _DOTFILES_CALLER_VARS_FILE
    Env->>Child: snapshots _DOTFILES_BASELINE_VARS, moves path to _DOTFILES_CALLER_OUT_FILE,<br/>unsets _DOTFILES_CALLER_VARS_FILE, sources (if non-empty) & deletes input file
    Child->>Child: reads _user_name (and any caller var) directly
    Child->>Wrap: _export sets var locally and appends single-quoted name=value to _DOTFILES_CALLER_OUT_FILE
    Child-->>Wrap: exit 0
    Wrap->>Caller: sources _DOTFILES_CALLER_VARS_FILE (if non-empty) and deletes temp file
```

- **Read access (caller → child):** `.dotfiles_env.sh` calls `_source_init_baseline_vars` to snapshot baseline variable names from `(POSIXLY_CORRECT=1; set)` into `_DOTFILES_BASELINE_VARS` (space-separated for BSD `awk` compatibility) before loading `_DOTFILES_CALLER_OUT_FILE` or running the script. Before executing any `_source` child, `_source_prepare_caller_vars_file` runs a single-pass `(POSIXLY_CORRECT=1; export -p; printf '__DOTFILES_SET_SEP__\n'; set) | awk` into a `mktemp` file (`_DOTFILES_CALLER_VARS_FILE`), excluding baseline vars, already-exported vars, and internal runtime vars while preserving multiline values, quotes, integers, readonly user vars, and Bash arrays. In `.dotfiles_env.sh`, the path is moved into the unexported `_DOTFILES_CALLER_OUT_FILE`, `_DOTFILES_CALLER_VARS_FILE` is unset (so plain non-`_source` sub-scripts cannot hijack the transport), and the input file is sourced if non-empty and deleted immediately. Because `_DOTFILES_BASELINE_VARS` is captured *before* sourcing those caller vars, caller variables propagate naturally down nested `_source` chains without needing to pass variable names as arguments, while `IFS` and internal runtime vars stay isolated.
- **Write access (child → caller):** Helpers that mutate caller variables call `_export <name> <value>`, which validates the identifier, single-quotes the value using pure POSIX parameter expansion, sets `<name>` locally via `eval`, and—when inside a `_source` child (`_DOTFILES_CALLER_OUT_FILE` is non-empty)—appends `name=quoted_value` to `_DOTFILES_CALLER_OUT_FILE` (reusing the same single transport file path for both directions).
- On non-zero exit, `_DOTFILES_CALLER_VARS_FILE` is deleted without applying partial assignments.
