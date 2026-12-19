if [ "${_DOTFILES_STRICT_MODE:-1}" = "1" ]; then
	set -eu
	if [ -n "${BASH_VERSION:-}" ]; then
		. "$_DOTFILES_DIR"/.src/lib/error_handling/_run_bash.sh
	fi
fi

_run_loose() {
	_DOTFILES_STRICT_MODE=0 "$@"
}

_run_strict() {
	_DOTFILES_STRICT_MODE=1 "$@"
}
