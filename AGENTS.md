# AGENTS.md

Guidelines for working in this dotfiles repository:

- **Keep scripts minimal and declarative.** Scripts under `programs/` and `shell/` should stay small (~10–40 lines), matching the existing repo style (`prompt -> write`, `echo` paths). Avoid helper-heavy parsers, state machines, or CRUD round-tripping in shell scripts.
- **2x complexity check.** If a replacement script is more than ~2x the length of what it replaces, stop and simplify — or ask before writing it.
- **No unasked-for features or conventions.** Do not invent extra prompts, sentinels, fallbacks, or special-case branches unless asked. Reuse existing dotfiles conventions and helpers.
- **Repo as single source of truth.** Keep config files (including gitignored `.private` files) inside `programs/<name>/` and link them via `files_link`.
- **Unified dot-separated naming.** Use dot-separated tokens for actions/modifiers (`<action>[.<os>][.private][.<name>].<ext>` for scripts/docs, `.<env_type>[.<os>][.<shell>][.private][.<name>]` for env files). Prefer framework prefix/modifiers first and kebab-case domain name last for new files; omit `.<os>` unless separating OS variants; use `.private` in filenames inside a single `files/` folder.
- **Never delete gitignored/private files without asking first.**
- **Keep shell profile files clean.** Never add program-specific PATH/env exports to `shell/{bash,zsh}/files/.*`; put them in `programs/<name>/.shell_env` instead.
- **POSIX `sh` + `shellcheck`.** Keep scripts under `.src/`, `programs/`, and `shell/` POSIX `sh`-compatible (`.shellcheckrc` uses `shell=sh`) and verify changes with `./.src/test.sh`.
- **Preview large rewrites.** Show the proposed shape before rewriting a script beyond a small edit.
