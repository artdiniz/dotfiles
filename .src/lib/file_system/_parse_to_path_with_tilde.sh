#!/usr/bin/env dotfiles

_path="$1"
_path_dirname="$(dirname "$_path")"
_path_filename="$(basename "$_path")"

_pretty_path_dirname="$(
	cd "$_path_dirname" || exit 1
	_pwd="$(pwd)"
	case "$_pwd" in
		"$HOME") printf '~' ;;
		"$HOME"/*) printf '%s/%s' '~' "${_pwd#"$HOME"/}" ;;
		*) printf '%s' "$_pwd" ;;
	esac
)"

printf '%s/%s' "$_pretty_path_dirname" "$_path_filename"
