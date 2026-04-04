
if [ "${_DOTFILES_STRICT_MODE:-1}" = "1" ]; then
    set -eu
    set -E 2>/dev/null || :
    set -o pipefail 2>/dev/null || :
fi

_.run_loose() {
	_DOTFILES_STRICT_MODE=0 "$@"
}

_.run_strict() {
	_DOTFILES_STRICT_MODE=1 "$@"
}
