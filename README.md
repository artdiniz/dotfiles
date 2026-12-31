# artdiniz dotfiles

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/artdiniz/dotfiles/master/install.sh | sh
```

Previews the default clone path (`~/workspace/artdiniz/dotfiles`, press `y` to edit or Enter to confirm), installs Xcode CLT on macOS if `git` is missing, clones the repo, and runs `programs/.dotfiles/install.sh` (with an optional git/SSH profile setup). Override the default path via `DOTFILES_DIR`.


# `programs*/<program_name>` and `shell/<shell_name>` folders

## Naming Convention

All framework scripts, companion docs, and env files use dot-separated tokens:

- **Scripts and companion docs:** `<action>[.<os>][.private][.<name>].<ext>`
  - Executable scripts use `.sh`; companion guides/docs can share the same pattern with `.md` (e.g. `postinstall.md`).
  - Use kebab-case for words inside `<name>` (e.g. `postinstall.vmnet-sync.sh`, `postinstall.0-install-cli.sh`).
- **Shell / terminal env files:** `.<env_type>[.<os>][.<shell>][.private][.<name>]` (no `.sh` extension).
- **Preferred order vs matching:** When creating or renaming files, put framework prefix/modifiers first and the domain name last (and omit `.<os>` unless separating OS variants). Runners and env loaders match dot-separated tokens (`<action>`, `<os>`, `<shell>`, `private`) in **any** position between dots, so domain-first dot names (e.g. `alias.terminal_env`, `ps1.terminal_env.zsh`, `work.files_link.sh`) work seamlessly.
- **OS and shell filtering:** When OS tokens (`macos`, `ubuntu`, `ubuntu_desktop`) appear in a filename, runners (`.src/lib/infra/_find_action_scripts.sh`) and env loaders (`.src/shell_env/.source_env_files`) automatically skip non-matching OSes. Env loaders also filter by shell token (`bash`, `zsh`, `sh`, `fish`).
- **Private files:** Keep all files inside a single `files/` directory (and scripts/env files at program root) with `.private` in the filename (ignored via root `.gitignore` patterns `*.private` and `*.private.*`).

## Lifecycle action scripts (`.src/<action>.sh`)

Discovered via `.src/lib/infra/_find_action_scripts.sh` (matching `<action>` between dots in any position on `*.sh` files, with OS filtering) and run through `.src/.dotfiles_run_prefixed.sh`:

- **`install` (`.src/install.sh`):** Install scripts (e.g. `install.sh`).
- **`installed` (planned convention):** Scripts that tell dotfiles whether a program is installed before running other scripts (default check is `which <program_name>`).
- **`postinstall` (`.src/postinstall.sh`):** Setup scripts to run after install (e.g. `postinstall.sh`, `postinstall.vmnet-sync.sh`, `postinstall.0-install-cli.sh`).
- **`uninstall` (`.src/uninstall.sh`):** Uninstall scripts (e.g. `uninstall.vmnet-sync.sh`, `uninstall.private.<pkg>.sh`).
- **`backup` (`.src/backup.sh`):** Backs up and restores targets declared by `files_link`, `files_copy`, and `files_modify` via `.src/backup.sh create <program>` (or shorthand `.src/backup.sh <program>`) and `.src/backup.sh restore <program>`. Under `create`, also runs any custom `backup*.sh` scripts (e.g. `backup.extensions.sh`) for command output or non-file state.
- **`about` (`.src/about.sh`):** Homepage/reference openers or docs (e.g. `about.sh`).

## Declarative file scripts (`.src/files_*.sh` and `dotfiles <script> --run`)

Discovered via `.src/lib/infra/_find_action_scripts.sh` (`*.sh` only, matching the action between dots in any position). Running a script directly prints paths (safe preview); passing `--run` dispatches through the matching `.src/files_*.sh` runner.

- **`files_link` (`.src/files_link.sh`):** Each line should `echo` either a destination path or `src_rel -> dest` (mapping a file inside `files/` to a custom destination). If `files/<src_rel>` isn't found, `.src/files_link.sh` automatically checks `files/<src_rel>.private` and strips `.private` on the created symlink.
- **`files_copy` (`.src/files_copy.sh`):** Each line should `echo` the path to copy from `files/`.
- **`files_modify` (`.src/files_modify.sh`):** Each line should `echo` the target file path to modify using patches inside `files/`.

## `files` folder

All files that will be linked, copied, modified, or used by scripts live inside `files/` (including gitignored `*.private` files).

## `backup` folder

`.src/files_link.sh`, `.src/files_copy.sh`, `.src/files_modify.sh`, and `.src/backup.sh` store a single latest backup per target by mirroring its full absolute path (without the leading `/`) under `<program>/backup/<abs-path-without-leading-slash>` (e.g. `programs/dia/backup/Users/.../Preferences`, `system_settings/backup/etc/pam.d/sudo_local`). `backup/` directories are gitignored via the root `.gitignore`.

For `files_modify` targets, `<file>` stores the full-file backup and `<file>.<prop>` stores the property-level backup (a 0-byte empty file when the key did not exist prior to modification, signaling key deletion on restore). Backups are kept after running `.src/backup.sh restore <program>`.

## `.shell_env` and `.terminal_env` files

Loaded by `.src/shell_env/.source_env_files` across `programs*/` and `envs*/` (matching `shell_env` or `terminal_env` between dots in any position, filtering optional OS/shell modifiers, and including hidden program folders like `programs/.dotfiles`):

- **`.shell_env` (and `.shell_env.*`):** Sourced in login shells. Put program-specific `PATH` and env exports here (e.g. `.shell_env`, `.shell_env.bash`, `.shell_env.zsh`, `.shell_env.private`).
- **`.terminal_env` (and `.terminal_env.*`):** Sourced in interactive shells for aliases, prompts, and terminal-only integrations (e.g. `.terminal_env`, `alias.terminal_env`, `ps1.terminal_env.zsh`, `.terminal_env.private`).

## Future Ideas
- **Directory-change custom env hooks:** Support running custom env scripts automatically when changing directories (via `chpwd_functions` in zsh and a `cd()` hook in bash — the pattern previously explored in `programs/git/user.shell_env` and `user.terminal_env.{zsh,bash}`) as a general dotfiles framework feature for invoking custom envs. Note: re-evaluate before building, since `mise` may already cover this use case.
