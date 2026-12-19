#!/usr/bin/env dotfiles

_file_path="$1"
_file_dirname="$(dirname "$_file_path")"
_file_name="$(basename "$_file_path")"

_inputed_file_content="$(cat; printf x)"
_inputed_file_content="${_inputed_file_content%x}"
_nl='
'
_file_content="${_inputed_file_content#"$_nl"}"

(
	cd "$_file_dirname" || exit 1
	printf '%s\n' "$_file_content" > "$_file_name"
)
