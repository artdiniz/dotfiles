#!/usr/bin/env dotfiles

mkdir -p "$HOME/.dotfiles/bin"

_dotfiles_src_real=""
if [ -d "$HOME/.dotfiles/src" ] && [ ! -L "$HOME/.dotfiles/src" ]; then
	_dotfiles_src_real="$(CDPATH='' cd -P "$HOME/.dotfiles/src" && pwd)"
fi
if [ "$_DOTFILES_DIR" != "$_dotfiles_src_real" ]; then
	rm -rf "$HOME/.dotfiles/src"
	ln -s "$_DOTFILES_DIR" "$HOME/.dotfiles/src"
fi

# TODO backup bash and zsh
# TODO add backup bash and xsh files execution to shell env
"$_DOTFILES_DIR"/.src/files_link.sh .dotfiles
"$_DOTFILES_DIR"/.src/files_link.sh bash
"$_DOTFILES_DIR"/.src/files_link.sh zsh

if _confirm "Set up git profile now?" "n"; then
	"$_DOTFILES_DIR"/programs/git/postinstall.sh
	"$_DOTFILES_DIR"/.src/files_link.sh git
	if [ "$(git -C "$_DOTFILES_DIR" remote get-url origin 2>/dev/null || true)" = "https://github.com/artdiniz/dotfiles.git" ]; then
		if _confirm "Switch dotfiles remote to SSH?" "y"; then
			git -C "$_DOTFILES_DIR" remote set-url origin git@github.com:artdiniz/dotfiles.git
		fi
	fi
fi
