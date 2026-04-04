
if [ "${_DOTFILES_STRICT_MODE:-1}" = "1" ]; then
    set -eu
    set -E 2>/dev/null || :
    set -o pipefail 2>/dev/null || :
fi

_run_loose() {
	_DOTFILES_STRICT_MODE=0 "$@"
}

_run_strict() {
	_DOTFILES_STRICT_MODE=1 "$@"
}
