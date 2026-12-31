_DOTFILES_HAS_ENV=1
_DOTFILES_DIR="$(CDPATH='' cd -- "$(dirname -- "$DOTFILES_ENV_FILE")/.." && pwd)"

# echo "=== BASH ENV RUN BASH_SOURCE[${BASH_SOURCE[@]}] \$0[$0] \$@[$@]"

# --- Must be dot-sourced (modify current shell state) ---

. "$_DOTFILES_DIR"/.src/lib/error_handling/_run_@.sh
. "$_DOTFILES_DIR"/.src/lib/error_handling/_trap_@.sh
. "$_DOTFILES_DIR"/.src/lib/error_handling/_throw.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_function_exists.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_source.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_export.sh

# --- Standalone scripts via _source ---

_source "$_DOTFILES_DIR"/.src/lib/infra/_create_string_var.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_find_action_scripts.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_get_script_path.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_json_utils.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_string_contains.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_string_starts_with.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_string_ends_with.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_string_padding_end.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_string_length_with_escapes.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_string_trim.sh
_source "$_DOTFILES_DIR"/.src/lib/infra/_grep_filter.sh

_source "$_DOTFILES_DIR"/.src/lib/view/_box.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_log.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_dotfiles_session_log.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_confirm.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_prompt_and_confirm.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_clear_n_lines_above.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_count_render_lines.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_render.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_select_alternative.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_select.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_unstyle.sh
_source "$_DOTFILES_DIR"/.src/lib/view/_style.sh

_source "$_DOTFILES_DIR"/.src/lib/os_detection/_is_macos.sh
_source "$_DOTFILES_DIR"/.src/lib/os_detection/_is_ubuntu.sh
_source "$_DOTFILES_DIR"/.src/lib/os_detection/_is_ubuntu_desktop.sh
_source "$_DOTFILES_DIR"/.src/lib/os_detection/_get_os.sh

_source "$_DOTFILES_DIR"/.src/lib/file_system/_backup_path.sh
_source "$_DOTFILES_DIR"/.src/lib/file_system/_create_and_write_file.sh
_source "$_DOTFILES_DIR"/.src/lib/file_system/_parse_to_path_with_tilde.sh

# Snapshot baseline shell/env/dotfiles variable names before loading caller vars
# or running the user script, so _source only forwards user/inherited variables.
_source_init_baseline_vars

# Move the _source transport file path into an unexported per-process variable so
# nested plain (non-_source) child scripts cannot see or write to it, then load
# any forwarded caller variables and remove the input file before _export appends.
_DOTFILES_CALLER_OUT_FILE="${_DOTFILES_CALLER_VARS_FILE:-}"
unset _DOTFILES_CALLER_VARS_FILE
if [ -n "$_DOTFILES_CALLER_OUT_FILE" ] && [ -f "$_DOTFILES_CALLER_OUT_FILE" ]; then
	if [ -s "$_DOTFILES_CALLER_OUT_FILE" ]; then
		# shellcheck disable=SC1090
		. "$_DOTFILES_CALLER_OUT_FILE"
	fi
	rm -f "$_DOTFILES_CALLER_OUT_FILE"
fi
