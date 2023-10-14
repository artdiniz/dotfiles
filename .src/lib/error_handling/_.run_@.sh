
if [ ${_DOTFILES_STRICT_MODE:-"1"} == "1" ]; then
    set -ueE -o pipefail
fi

function _.run_loose {
	_DOTFILES_STRICT_MODE=0 $@
}

function _.run_strict {
	_DOTFILES_STRICT_MODE=1 $@
}