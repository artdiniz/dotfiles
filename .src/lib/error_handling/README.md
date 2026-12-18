# Error Capture Architecture

How errors propagate from a failing command up to a formatted stack trace.

## Components

| File | Role |
|------|------|
| `programs/.dotfiles/files/dotfiles` | Shebang interpreter — bootstraps env via `BASH_ENV`, sets `_DOTFILES_SCRIPT` |
| `lib/error_handling/_run_@.sh` | Strict mode (`set -eu`, `set -E`, `pipefail`) |
| `lib/error_handling/_trap_@.sh` | Traps (`ERR`, `EXIT`, `INT`, `HUP`), `_trap_err`, `exit` override, formatter |
| `lib/error_handling/_throw.sh` | Manual error throwing (`_throw 1 "message"`) |
| `lib/infra/_source.sh` | Wraps standalone scripts as functions; manages call-stack file |

## Shared state

| Name | Type | Purpose |
|------|------|---------|
| `_trap_stack_position` | exported var | Depth counter, incremented on each new process |
| `_TRAP_ERROR_FILE` | exported file path | Raw call-stack data (`position\|info` lines) |
| `_TRAP_ERROR_FILE.printed` | flag file | Cross-process dedup — once printed, others skip |
| `_trap_err_handled` | per-process var | Prevents re-entry after `_source` wrapper handles |
| `_trap_exit_intentional` | per-process var | Distinguishes explicit `exit N` from `set -e` failure |
| `_DOTFILES_SCRIPT` | exported var | Current script path (for traps when `$0` is bash) |
| `_throw_error_message` | per-process var | Custom message from `_throw`, overrides default `[UNCAUGHT ERROR]` |

## Call-stack file format

Each line is raw data, no formatting:

```
position|info
```

- `_source` wrapper pushes: `1|/path/to/parent.sh:42` (caller info)
- `_trap_err` pushes: `2|exit code 127 at /path/to/child.sh:5` (failure point)

The formatter (`_print_call_stack`) reverses the file (deepest first), then prefixes each line with `error stack ` and appends `|@| exit code N`.

## Lifecycle

```mermaid
flowchart TD
    Start([User runs script.sh]) --> Shebang["#!/usr/bin/env dotfiles"]
    Shebang --> Interp[dotfiles interpreter]
    Interp --> SetEnv["export DOTFILES_ENV_FILE<br/>export BASH_ENV<br/>set _DOTFILES_SCRIPT"]
    SetEnv --> SourceEnv[". $DOTFILES_ENV_FILE"]
    SourceEnv --> RunSh["_run_@.sh: set -eu, set -E, pipefail"]
    RunSh --> TrapSh["_trap_@.sh: register ERR/EXIT/INT/HUP traps"]
    TrapSh --> Other[other libs sourced]
    Other --> RunScript[". $_script $@"]
    RunScript --> ScriptBody[script body executes]
```

## Error path: `_source`d call (inline, error cascades to caller)

```mermaid
sequenceDiagram
    participant Caller as caller.sh (pos 1)
    participant Wrapper as _confirm wrapper
    participant Child as _confirm.sh (pos 2)
    participant File as _TRAP_ERROR_FILE
    participant Out as stderr

    Caller->>Wrapper: _confirm "..." "n"
    Wrapper->>File: rm .printed
    Wrapper->>File: append "1|caller.sh:LINE"
    Wrapper->>Wrapper: record _stack_lines_after_push
    Wrapper->>Child: exec subprocess
    Child->>Child: read fails (/dev/tty)
    Child->>File: _trap_err appends "2|exit code 1 at _confirm.sh:17"
    Child-->>Wrapper: exit 1
    Wrapper->>Wrapper: file grew? yes → real error
    Wrapper->>Out: _print_call_stack (touches .printed)
    Wrapper->>File: pop (truncate to lines_before)
    Wrapper->>Caller: _trap_err_handled=1, return 1
    Caller->>Caller: set -e triggers ERR
    Caller->>Caller: _trap_err sees handled>0, returns
    Caller-->>Out: (no double print)
```

## Error path: `_source`d call inside `if` (parent doesn't error)

```mermaid
sequenceDiagram
    participant Caller as caller.sh
    participant Wrapper as _confirm wrapper
    participant Child as _confirm.sh

    Caller->>Wrapper: if _confirm "..." "n"; then
    Wrapper->>Wrapper: rm .printed (fresh state)
    Wrapper->>Child: exec
    Child->>Child: error
    Child-->>Wrapper: exit 1
    Wrapper->>Wrapper: file grew, real error → print
    Wrapper-->>Caller: return 1
    Caller->>Caller: if consumes exit code (no ERR fires)
    Caller->>Caller: continues script
```

## Intentional exit: `_confirm` answering "no"

```mermaid
sequenceDiagram
    participant Caller as caller.sh
    participant Wrapper as _confirm wrapper
    participant Child as _confirm.sh
    participant File as _TRAP_ERROR_FILE
    participant Out as stderr

    Caller->>Wrapper: if _confirm "..." "n"; then
    Wrapper->>File: append "1|caller.sh:LINE"
    Wrapper->>Wrapper: record _stack_lines_after_push
    Wrapper->>Child: exec
    Child->>Child: read user input "n"
    Child->>Child: exit 1 (overridden exit() sets _trap_exit_intentional=1)
    Child->>Child: EXIT trap → _trap_exit checks flag → skips _trap_err
    Note over Child,File: NO entry pushed
    Child-->>Wrapper: exit 1
    Wrapper->>Wrapper: file did NOT grow → intentional, skip print
    Wrapper->>File: pop (truncate)
    Wrapper-->>Caller: return 1
    Note over Out: silent — no [UNCAUGHT ERROR]
    Caller->>Caller: if consumes exit code, takes else branch
```

## Error path: plain subprocess (BASH_ENV cascade)

```mermaid
sequenceDiagram
    participant Parent as parent.sh (pos 1)
    participant Sub as $() subshell
    participant Child as child.sh (pos 2, plain)
    participant File as _TRAP_ERROR_FILE
    participant Out as stderr

    Parent->>Sub: var="$(child.sh)"
    Sub->>Child: exec (BASH_ENV sources env)
    Child->>Child: command fails
    Child->>File: _trap_err appends "2|exit code 127 at child.sh:5"
    Child->>Child: not root, .printed not set
    Child-->>Sub: exit 127
    Sub-->>Parent: var=$() returned non-zero
    Parent->>Parent: set -e triggers ERR
    Parent->>File: _trap_err appends "1|exit code 127 at parent.sh:N"
    Parent->>Out: _print_call_stack (touches .printed)
    Parent-->>Out: full stack (deepest first)
```

## Decision tree inside `_trap_err`

```mermaid
flowchart TD
    Start([_trap_err fired]) --> Handled{_trap_err_handled<br/>> 0?}
    Handled -->|yes| Return[return early]
    Handled -->|no| Increment[increment flag]
    Increment --> Push[append 'pos|exit code N at script:line'<br/>to _TRAP_ERROR_FILE]
    Push --> CheckRoot{position == 1?}
    CheckRoot -->|no| Exit[exit with code]
    CheckRoot -->|yes| CheckPrinted{.printed<br/>exists?}
    CheckPrinted -->|yes| Exit
    CheckPrinted -->|no| Print[touch .printed<br/>_print_call_stack]
    Print --> Exit
```

## Decision tree inside `_source` wrapper

```mermaid
flowchart TD
    Start([wrapper called]) --> Clear["rm -f .printed<br/>(allow fresh state)"]
    Clear --> Caller["compute caller_info<br/>(via 'caller 0' or fallback to $0)"]
    Caller --> Push["append 'position|caller_info'<br/>to _TRAP_ERROR_FILE"]
    Push --> Record["record _stack_lines_after_push"]
    Record --> Exec[exec target script]
    Exec --> Result{success?}
    Result -->|yes| PopOk[pop our entry]
    PopOk --> Done[return]
    Result -->|no| LinesGrew{file grew<br/>after run?}
    LinesGrew -->|no| PopErr[pop our entry]
    LinesGrew -->|yes| CheckPrinted{.printed exists?}
    CheckPrinted -->|no| PrintIt[touch .printed<br/>_print_call_stack]
    CheckPrinted -->|yes| PopErr
    PrintIt --> PopErr
    PopErr --> Flag[_trap_err_handled=1]
    Flag --> ReturnErr[return exit code]
```

## How intentional `exit N` is detected

The `exit` builtin is overridden:

```sh
exit() { _trap_exit_intentional=1; builtin exit "$@"; }
```

Two layers of detection:

**Inside the child process (in-process):**
- **Explicit `exit N`** → goes through the function → `_trap_exit_intentional=1` → EXIT trap skips `_trap_err` → no entry pushed
- **`set -e` failure** → shell exits internally without calling `exit` → flag stays 0 → ERR trap calls `_trap_err` → pushes entry

**At the `_source` wrapper boundary (cross-process):**
- After child returns non-zero, wrapper compares file line count before vs after the child ran
- **File grew** → child pushed an error entry → real error → print
- **File didn't grow** → child exited intentionally → silent (no `[UNCAUGHT ERROR]`)

This is what makes `if _confirm "..." "n"` answering "no" work without showing an error.

## Why this design

| Concern | Solution |
|---------|----------|
| Single source of truth for formatting | `_print_call_stack` is the only formatter |
| Raw data in file (no pre-formatting) | File stores `pos\|info`, formatter adds `error stack ` prefix and `|@|` |
| Cross-process dedup | `.printed` flag file (touched once, checked everywhere) |
| Stack semantics (push/pop) | `_source` wrapper truncates back to recorded line count |
| Independent errors print | Wrapper clears `.printed` at entry — fresh state per call |
| Root catches plain subprocess errors | `_trap_err` writes its entry; root reads accumulated file |
| Intentional `exit N` doesn't print | File-growth check at the wrapper boundary |
| Deepest entry first in output | Reverse file (`tail -r` or `tac`) before formatting |

## Known limitations

- **`var="$(_source_d_func)"`**: wrapper runs in `$()` subshell, sets `_trap_err_handled=1` in subshell scope only. Parent's `set -e` triggers ERR in parent (flag still 0 there). However, `.printed` was touched by the wrapper, so parent's `_trap_err` sees it and skips — no double-print.
- **Pure POSIX sh**: `ERR` trap is bash/ksh only. Falls back to `EXIT` trap for error detection (line numbers may be less precise).
- **`builtin` keyword**: bash-only. Pure sh can't override `exit` cleanly, so the `set -e` vs explicit-exit distinction degrades.
- **`BASH_ENV` is bash-specific**: plain subprocess scripts (no shebang) only get error handling under bash. Switching to POSIX `ENV` would require all scripts to use `#!/usr/bin/env dotfiles` explicitly.
