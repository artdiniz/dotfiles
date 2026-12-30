#!/bin/sh
set -eu

_repo_url="${DOTFILES_REPO:-https://github.com/artdiniz/dotfiles.git}"
# shellcheck disable=SC2088
_dotfiles_dir="${DOTFILES_DIR:-~/workspace/artdiniz/dotfiles}"

_clear_lines() {
	_i=0
	while [ "$_i" -lt "$1" ]; do
		printf '\033[1A\033[2K'
		_i=$((_i + 1))
	done
	printf '\r'
}

while true; do
	printf 'Dotfiles directory: \033[4m%s\033[0m\n\n\033[36mEdit path? [y/N]\033[0m ' "$_dotfiles_dir"
	read -r _edit < /dev/tty

	case "$_edit" in
		y|Y)
			_clear_lines 3
			printf 'Dotfiles directory (%s): ' "$_dotfiles_dir"
			read -r _input < /dev/tty
			if [ -n "$_input" ]; then
				_dotfiles_dir="$_input"
			fi
			_clear_lines 1
			;;
		''|n|N)
			_clear_lines 2
			printf '\n'
			break
			;;
		*)
			_clear_lines 3
			;;
	esac
done

# shellcheck disable=SC2088
case "$_dotfiles_dir" in
	"~") _dotfiles_dir="$HOME" ;;
	"~/"*) _dotfiles_dir="$HOME/${_dotfiles_dir#"~/"}" ;;
esac

if ! git --version >/dev/null 2>&1; then
	if [ "$(uname -s)" = "Darwin" ] && ! xcode-select -p >/dev/null 2>&1; then
		xcode-select --install 2>/dev/null || true
		printf 'Finish installing Xcode Command Line Tools, then press Enter... '
		read -r _ < /dev/tty
	fi
	if ! git --version >/dev/null 2>&1; then
		printf 'Error: git is required.\n' >&2
		exit 1
	fi
fi

if [ ! -e "$_dotfiles_dir" ] && [ ! -L "$_dotfiles_dir" ]; then
	mkdir -p "$(dirname -- "$_dotfiles_dir")"
	git clone "$_repo_url" "$_dotfiles_dir"
elif [ ! -f "$_dotfiles_dir/programs/.dotfiles/install.sh" ]; then
	printf 'Error: %s already exists and is not a dotfiles repo.\n' "$_dotfiles_dir" >&2
	exit 1
fi

"$_dotfiles_dir/programs/.dotfiles/files/dotfiles" "$_dotfiles_dir/programs/.dotfiles/install.sh"
