# Postinstall Simplification & Framework Suggestions

This document explains step by step what was in the previous 248-line `programs/git/postinstall.sh` (from the initial prototype), why each piece was added, what is actually needed in `postinstall.sh`, and which ideas belong in the dotfiles framework instead.

## Summary Table

| # | Piece in the 248-line script | Approx. lines | Why I added it | Verdict |
|---|---|---:|---|---|
| 1 | Bypassing `_get_script_path` | 1 | `_get_script_path.sh` returned `.src/lib/infra` instead of the caller dir | **Framework bug to fix** |
| 2 | Env name regex validation | 6 | Prevent path traversal / invalid folder names | **Drop** (keep empty check only) |
| 3 | Custom workspace dir prompt & tilde/HOME converters | 45 | Let users pick arbitrary folders outside `~/workspace/<env>/` | **Drop** (edit plain text files for one-offs) |
| 4 | Reverse-parsing `files_link.private.sh` + `git config --get` to preload defaults | 65 | Make re-running `postinstall.sh` act like an edit form | **Drop** (dotfiles are plain text; edit directly) |
| 5 | SSH key quoting/unescaping helpers | 50 | Support spaces/quotes in SSH key paths across round-trips | **Drop** (standard `~/.ssh/<env>_ed25519` paths don't need it) |
| 6 | `-` sentinel to clear fields | 12 | Allow unsetting preloaded values | **Drop** (only existed because of preloading) |
| 7 | Stale `includeIf` & stale symlink cleanup on relocation | 10 | Remove old entries when a workspace dir moved | **Drop** (or framework `files_unlink`/prune later) |
| 8 | Idempotent update of `files_link.private.sh` | 30 | Avoid duplicate `echo` lines on re-run | **Keep, simplified to 4 lines** (`grep -qxF`) |
| 9 | Missing SSH key warning note | 6 | Remind user to run `ssh-keygen` | **Drop** (`ssh` already reports missing keys) |
| 10 | Interactive `Link git config files now?` prompt | 7 | Save running `files_link.sh --run` separately | **Framework orchestration** (`.src/postinstall.sh`) |

---

## Step-by-Step Breakdown

### 1. Bypassing `_get_script_path`
- **What it did:** Used `_SCRIPT_PATH="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"` instead of `_get_script_path`.
- **Why:** `.src/lib/infra/_get_script_path.sh` runs via `_source`, so `$0` inside it resolves to `.src/lib/infra/_get_script_path.sh` instead of the calling script. Test `9.14` caught it writing files into `.src/lib/infra/`.
- **What's really needed:** Keep the direct `$0` lookup for now, and fix `_get_script_path.sh` at the framework level — `programs/vscode/postinstall_1_add_extensions.sh` and `programs/vscode/backup_extensions.sh` also call it.

### 2. Env Name Regex Validation
- **What it did:** Rejected `.`, `..`, and any character outside `[A-Za-z0-9._-]`.
- **Why:** Defensive guard against weird directory names or accidental slashes.
- **What's really needed:** Just `[ -n "$_git_env_name" ] || _throw 1 "Git env name cannot be empty"`. A personal interactive script doesn't need multi-line character-class validation.

### 3. Custom Workspace Directory Prompt & Path Converters
- **What it did:** Prompted for a custom workspace directory, then ran `_normalize_tilde_path`, `_expand_tilde_path`, and `_to_home_expr` (with `sed` escaping for `\`, `"`, and `` ` ``) to translate between `$HOME/...`, `~/...`, and literal `\$HOME/...`.
- **Why:** Speculative support for placing workspaces outside `~/workspace/<env>/` and preserving `$HOME` portability inside `files_link.private.sh`.
- **What's really needed:** Assume `~/workspace/$_git_env_name/`. If a single repo or workspace ever lives somewhere else, editing the 1-line `includeIf` in `.gitconfig_envs.private` and the 1-line `echo` in `files_link.private.sh` takes 5 seconds.

### 4. Reverse-Parsing `files_link.private.sh` & `git config --get` to Preload Defaults
- **What it did:** Scanned `files_link.private.sh` with `case` globbing and prefix/suffix stripping to recover the previous workspace directory, and ran `git config --file ... --get` on `user.name`, `user.email`, and `core.sshCommand` to prefill prompts.
- **Why:** Tried to turn a simple setup script into a stateful editor/CRUD CLI.
- **What's really needed:** Nothing. The generated files are tiny plain-text configs inside `programs/git/`; editing them directly is simpler and less error-prone than maintaining a shell-script parser.

### 5. SSH Key Quoting / Unescaping Helpers
- **What it did:** `_escape_single_quotes`, `_unescape_single_quotes`, `_format_ssh_command`, and `_extract_ssh_key_from_command` (~50 lines) handled paths containing spaces or single quotes and parsed them back out of `core.sshCommand`.
- **Why:** Only needed to round-trip arbitrary paths back into the preloaded prompt from step 4.
- **What's really needed:** One line:
  ```sh
  if [ -n "$_git_ssh_key" ]; then
      git config --file "$_env_file" core.sshCommand "ssh -i $_git_ssh_key -o IdentitiesOnly=yes"
  fi
  ```

### 6. `-` Sentinel to Clear Fields
- **What it did:** Treated `-` as "unset this key" instead of a literal value.
- **Why:** Once prompts were preloaded (step 4), pressing Enter kept the old value, so there was no way to clear a field without inventing a sentinel.
- **What's really needed:** Nothing once preloading is gone — pressing Enter on the optional SSH key prompt simply omits `core.sshCommand`. If sentinel clearing is ever wanted across scripts, it belongs in `_prompt_and_confirm.sh`.

### 7. Stale `includeIf` & Stale Symlink Cleanup on Relocation
- **What it did:** Removed the old `includeIf.gitdir:...` section and deleted the old symlink if the user changed a workspace directory.
- **Why:** Followed from step 3 (relocating a workspace directory through re-running `postinstall.sh`).
- **What's really needed:** Not needed in `postinstall.sh`. If automatic cleanup ever becomes useful across programs, it belongs in `.src/files_link.sh` (e.g., pruning stale links or a `files_unlink` helper).

### 8. Idempotent Update of `files_link.private.sh`
- **What it did:** Read `files_link.private.sh`, filtered out the header and the current env's old line, collected all other env lines into `$_preserved_lines`, and rewrote the entire file (~30 lines).
- **Why:** Needed so running `postinstall.sh` twice (or adding a second env) doesn't create duplicate lines.
- **What's really needed:** 4 lines:
  ```sh
  [ -f "$_links_file" ] || printf '%s\n\n%s\n' '#!/usr/bin/env dotfiles' 'echo "$HOME/.gitconfig_envs"' > "$_links_file"
  _link_line="echo \"$_git_env_name/.gitconfig -> \$HOME/workspace/$_git_env_name/.gitconfig\""
  if ! grep -qxF "$_link_line" "$_links_file"; then
      printf '%s\n' "$_link_line" >> "$_links_file"
  fi
  ```

### 9. Missing SSH Key Warning Note
- **What it did:** Expanded `~/` and printed an `ssh-keygen` suggestion if the key file didn't exist yet.
- **Why:** Friendly onboarding message.
- **What's really needed:** Nothing — `ssh` already tells you immediately if a key path is missing.

### 10. Interactive `Link git config files now?` Prompt
- **What it did:** Prompted with `_confirm` at the end of `postinstall.sh` and invoked `.src/files_link.sh` directly.
- **Why:** Convenience so linking happens right after creating the profile.
- **What's really needed:** Keep `postinstall.sh` focused on generating config files. If auto-linking after postinstall is useful across programs, `.src/postinstall.sh` should orchestrate it instead of each program script calling `.src/files_link.sh`.

---

## Dotfiles Framework Improvements Worth Considering Later

1. **Fix `.src/lib/infra/_get_script_path.sh`:** Right now it breaks because `_source` runs it as a separate script where `$0` is the helper itself. Either dot-source it or pass/export the caller script path from `.src/.dotfiles_env.sh` / `_source.sh` so `programs/git/postinstall.sh` and `programs/vscode/*.sh` get the true caller directory.
2. **Create parent directories in `.src/lib/file_system/_create_and_write_file.sh`:** Adding `mkdir -p "$_file_dirname"` removes repeated `mkdir -p "$(dirname ...)"` boilerplate from callers.
3. **Optional `_append_unique_line` helper in `.src/lib/file_system/`:** If other `postinstall` scripts start appending lines to `files_link.private.sh` or other lists, extract the `grep -qxF` pattern once.
4. **Optional post-install link orchestration in `.src/postinstall.sh`:** Decide whether `.src/postinstall.sh` should offer to run `.src/files_link.sh` after running a program's `postinstall` script(s).
5. **Optional `files_unlink` / stale-link cleanup in `.src/files_link.sh`:** Useful if entries are frequently removed or moved across programs.
6. **Directory-change custom env hooks:** Already noted under **Future Ideas** in `README.md` (evaluate against `mise` first).
