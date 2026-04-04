export _DOTFILES_HAS_ENV=1
_DOTFILES_DIR="$(CDPATH= cd -- "$(dirname -- "$DOTFILES_ENV_FILE")/.." && pwd)"
_DOTFILES_PRIVATE_ENV_FILE=".shell_env_private"

# echo "=== BASH ENV RUN BASH_SOURCE[${BASH_SOURCE[@]}] \$0[$0] \$@[$@]"

# shellcheck source=SCRIPTDIR/lib/view/error_handling/_.run_@.sh
. "$_DOTFILES_DIR"/.src/lib/error_handling/_.run_@.sh

# shellcheck source=SCRIPTDIR/lib/view/error_handling/_.trap_@.sh
. "$_DOTFILES_DIR"/.src/lib/error_handling/_.trap_@.sh

# shellcheck source=SCRIPTDIR/lib/view/error_handling/_.throw.sh
. "$_DOTFILES_DIR"/.src/lib/error_handling/_.throw.sh

# shellcheck source=lib/infra/_path_utils.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_path_utils.sh

# shellcheck source=lib/infra/_json_utils.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_json_utils.sh

# shellcheck source=lib/infra/_string_utils.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_string_utils.sh

# shellcheck source=SCRIPTDIR/lib/infra/_.function_exists.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_.function_exists.sh

# shellcheck source=SCRIPTDIR/lib/infra/_.source.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_.source.sh

# shellcheck source=lib/infra/_create_string_var.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_create_string_var.sh

# shellcheck source=lib/infra/_grep.sh
. "$_DOTFILES_DIR"/.src/lib/infra/_grep.sh

# shellcheck source=lib/view/_box.sh
. "$_DOTFILES_DIR"/.src/lib/view/_box.sh

# shellcheck source=SCRIPTDIR/lib/view/_.log.sh
. "$_DOTFILES_DIR"/.src/lib/view/_.log.sh

# shellcheck source=lib/view/_prompt_and_confirm.sh
. "$_DOTFILES_DIR"/.src/lib/view/_prompt_and_confirm.sh

_.source "$_DOTFILES_DIR"/.src/lib/view/_confirm.sh

# shellcheck source=lib/view/_render.sh
. "$_DOTFILES_DIR"/.src/lib/view/_render.sh

# shellcheck source=SCRIPTDIR/lib/view/_.select.sh
. "$_DOTFILES_DIR"/.src/lib/view/_.select.sh

# shellcheck source=SCRIPTDIR/lib/view/_.unstyle.sh
. "$_DOTFILES_DIR"/.src/lib/view/_.unstyle.sh

# shellcheck source=SCRIPTDIR/lib/view/_.style.sh
. "$_DOTFILES_DIR"/.src/lib/view/_.style.sh

# shellcheck source=lib/os_detection/is_get_os.sh
. "$_DOTFILES_DIR"/.src/lib/os_detection/is_get_os.sh

# shellcheck source=lib/file_system/_create_and_write_file.sh
. "$_DOTFILES_DIR"/.src/lib/file_system/_create_and_write_file.sh

# shellcheck source=lib/file_system/_parse_to_path_with_tilde.sh
. "$_DOTFILES_DIR"/.src/lib/file_system/_parse_to_path_with_tilde.sh
