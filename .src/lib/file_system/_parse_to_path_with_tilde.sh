#!/usr/bin/env dotfiles

_path="$1"
_path_dirname="$(dirname "$_path")"
_path_filename="$(basename "$_path")"

_pwd="$(cd "$_path_dirname" && pwd)"
case "$_pwd" in
	"$HOME") printf '%s/%s' '~' "$_path_filename" ;;
	"$HOME"/*) printf '%s/%s/%s' '~' "${_pwd#"$HOME"/}" "$_path_filename" ;;
	*) printf '%s/%s' "$_pwd" "$_path_filename" ;;
esac
