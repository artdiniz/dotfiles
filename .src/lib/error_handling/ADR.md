# ADR: Error Handling System

## Status
Accepted

## Context
The dotfiles project needs a robust error handling system that:
- Catches uncaught errors and displays a formatted stack trace
- Works across nested script executions and function calls
- Remains as POSIX sh-compatible as possible
- Provides correct file names and line numbers in error output

## Decision

### Architecture Overview

The error handling system consists of four layers:

```
.dotfiles_env_source.sh    Bootstrap: re-executes script with BASH_ENV set
        |
.dotfiles_env.sh           Environment: sources all libraries (via BASH_ENV)
        |
_.run_@.sh                 Strict mode: set -eu, pipefail, -E (progressive)
_.trap_@.sh                Traps: ERR (progressive), EXIT, INT/HUP
_.throw.sh                 Manual error throwing
_.source.sh                Script-as-function wrapper
```

### Bootstrap Flow

```
User runs: files_link.sh git
        |
        v
.dotfiles_env_source.sh is sourced
        |
        v
_DOTFILES_HAS_ENV not set?
        |
    yes |
        v
Re-execute script via:
  bash -c "BASH_ENV=.dotfiles_env.sh $0 $@"
        |
        v
New bash process starts
        |
        v
BASH_ENV fires -> .dotfiles_env.sh sourced
        |
        v
_.run_@.sh  -> set -eu (+ -E, pipefail as progressive enhancements)
_.trap_@.sh -> registers EXIT, INT/HUP traps (+ ERR as progressive)
              -> increments _trap_stack_position (1 for top-level)
              -> creates shared _TRAP_ERROR_FILE in /tmp
_.source.sh -> defines _.source() utility
(all other libs sourced)
        |
        v
_DOTFILES_HAS_ENV=1, so bootstrap guard passes
        |
        v
Script body executes
```

### Two Execution Models

#### 1. Script-to-Script (child process via direct execution)

When a script executes another script as a child process, `BASH_ENV` fires in the child, incrementing `_trap_stack_position` and registering traps automatically.

```
files_link.sh (position=1)
        |
        v
    "$_program_path/files_link.sh"   (child process)
        |
        v
    BASH_ENV fires -> position=2, traps registered
        |
        v
    Error occurs at line N
        |
        v
    ERR trap fires (bash) or EXIT trap fires (sh fallback)
        |
        v
    _.trap_err writes "|2| at child.sh:N" to shared _TRAP_ERROR_FILE
    exits with error code
        |
        v
    Parent sees non-zero exit
        |
        v
    Parent's ERR/EXIT trap fires
        |
        v
    _.trap_err writes "|1| at files_link.sh:M" (skipped if already exists)
    Reads full _TRAP_ERROR_FILE
    Prints:
        [UNCAUGHT ERROR]
        error stack |2| exit code 127 at child.sh:N
        error stack |1| exit code 127 at files_link.sh:M
        error stack |@| exit code 127
```

#### 2. _.source (script-as-function via _.source wrapper)

`_.source` converts a standalone script into a callable function. When called, the function spawns a new bash process that sources the env and then sources the target script. This gives proper `$LINENO` tracking.

```
_.source "$DIR/_confirm.sh"
  -> creates function: _confirm() { ... bash -c '...' ... }

files_link.sh calls: _confirm "prompt" "n"
        |
        v
    Wrapper captures caller info via `caller 0`
    Builds _TRAP_PARENT_STACK with "|position| script:line"
    Decrements _trap_stack_position (avoids double-counting bash -c level)
        |
        v
    bash -c '. "$BASH_ENV"; _onerror() { ... }; . "$_confirm.sh" "$@"'
        |
        v
    BASH_ENV fires -> position incremented, traps registered
    _onerror defined -> overrides default error handler
    _confirm.sh sourced -> executes with proper $LINENO tracking
        |
        v
    Error occurs at _confirm.sh:15
        |
        v
    _.trap_err fires -> finds _onerror defined -> calls it
        |
        v
    _onerror prints full stack using _TRAP_PARENT_STACK:
        [UNCAUGHT ERROR]
        error stack |2| exit code 1 at _confirm.sh:15
        error stack |1| files_link.sh:77
        error stack |@| exit code 1
```

### Deduplication Mechanisms

Multiple traps can fire for a single error (ERR + EXIT, subshell + parent). The system prevents duplicate output through:

1. **`_trap_err_handled` counter**: Prevents EXIT trap from calling `_.trap_err` if ERR trap already handled it. Incremented on each `_.trap_err` call.

2. **`_TRAP_ERROR_FILE.printed` flag file**: Prevents position-1 handler from printing twice. The first position-1 invocation creates this file; subsequent ones see it and skip printing.

3. **`grep` deduplication on write**: Before writing a stack entry, checks if an entry for that position already exists in the shared file. Prevents `$()` subshells from creating duplicate position entries.

### Progressive Enhancement Strategy

The system is written in POSIX sh-compatible syntax but progressively enables bash features where available:

| Feature | Bash | POSIX sh |
|---------|------|----------|
| `ERR` trap | Exact error line via `$LINENO` | Not available |
| `set -E` | ERR trap inherited by functions | Not available |
| `set -o pipefail` | Pipe failures caught | Not available |
| `EXIT` trap | Fallback error detection | Primary error detection |
| `set -eu` | Available | Available |
| `INT`/`HUP` traps | Available | Available |

Progressive enablement pattern:
```sh
set -eu                            # POSIX: always enabled
set -E 2>/dev/null || :            # Bash: silently ignored in sh
set -o pipefail 2>/dev/null || :   # Bash: silently ignored in sh
trap '...' ERR 2>/dev/null || :    # Bash: silently ignored in sh
trap '...' EXIT                    # POSIX: always enabled
```

When ERR trap is unavailable, the EXIT trap detects non-zero exit codes and calls `_.trap_err` as a fallback. Line numbers may be less precise (exit point vs. error point).

### Shared State

| Variable/File | Scope | Purpose |
|---|---|---|
| `_trap_stack_position` | Exported, per-process | Tracks nesting depth (incremented by BASH_ENV) |
| `_TRAP_ERROR_FILE` | Exported, shared across all processes | Accumulates stack entries from all levels |
| `_TRAP_ERROR_FILE.printed` | File flag, shared | Prevents duplicate error output at position 1 |
| `_TRAP_PARENT_STACK` | Env var, set by `_.source` wrapper | Carries parent call-site info for `_onerror` |
| `_trap_err_handled` | Per-process variable | Prevents EXIT from re-triggering after ERR |

### Hook Points

| Hook | When called | Use case |
|---|---|---|
| `_onerror` | Inside `_.trap_err`, if defined | Custom error handling (used by `_.source`) |
| `_.onexit` | Inside `_.trap_exit`, on any exit | Cleanup on script exit |
| `_.oninterrupt` | Inside `_.trap_interruption` | Custom Ctrl+C handling |

### File Layout

```
.src/
  .dotfiles_env_source.sh          # Bootstrap entry point
  .dotfiles_env.sh                 # Environment loader (sourced via BASH_ENV)
  lib/
    error_handling/
      _.run_@.sh                   # Strict mode settings
      _.trap_@.sh                  # Trap registration and handlers
      _.throw.sh                   # Manual error throwing utility
    infra/
      _.source.sh                  # Script-to-function converter
```

## Consequences

### Benefits
- Full stack traces with file names and line numbers across nested scripts
- POSIX sh-compatible syntax with bash features as progressive enhancements
- Scripts converted via `_.source` behave like functions but retain per-file `$LINENO` tracking
- Automatic environment setup via `BASH_ENV` for all child processes
- Deduplication prevents confusing repeated error output

### Trade-offs
- Relies on temp files in `/tmp` for cross-process communication (cleaned up on success, may linger on crashes)
- `_.source` scripts cannot use `return` (they are standalone scripts, must use `exit`)
- Line numbers in EXIT-only fallback (non-bash shells) are less precise
- `BASH_ENV` mechanism requires bash for the bootstrap; pure sh scripts need manual env sourcing
