#!/bin/sh
_dotfiles_src_dir="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
"$_dotfiles_src_dir/../programs/.dotfiles/files/dotfiles" "$_dotfiles_src_dir/.dotfiles_run_prefixed.sh" postinstall "$@"
