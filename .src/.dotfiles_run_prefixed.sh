#!/usr/bin/env dotfiles

_scripts_prefix="$1"
_program_name="${2:-}"
if [ -z "$_program_name" ]; then
    _throw 1 "Missing program name"
fi


_program_path="$_program_name"

if [ -d "$_program_path" ]; then
    _program_path="$(CDPATH='' cd -P -- "$_program_path" || exit 1; pwd -P)"
elif [ -d "$_DOTFILES_DIR/programs/$_program_path" ]; then
    _program_path="$_DOTFILES_DIR/programs/$_program_path"
elif [ -d "$_DOTFILES_DIR/shell/$_program_path" ]; then
    _program_path="$_DOTFILES_DIR/shell/$_program_path"
else
    _throw 1 "Unknown program $_program_path"
fi


_program_relative_path="${_program_path##"$_DOTFILES_DIR/"}"

if [ "$_program_relative_path" = "$_program_path" ]; then
    _throw 1 "Not a dotfiles program: $_program_path"
fi

_found_scripts="$(_find_action_scripts "$_program_path" "$_scripts_prefix")"
if [ -z "$_found_scripts" ]; then
	_throw 1 "No $_scripts_prefix script found in $_program_path"
fi

_prefixed_scripts="$(
	while IFS= read -r _entry; do
		[ -n "$_entry" ] || continue
		file="${_entry##*/}"
		printf '%s/%s\n' "$_program_relative_path" "$file"
	done <<EOF
$_found_scripts
EOF
)"

_selected_scripts="$(_select "Select which scripts you want to run" "$_prefixed_scripts")"

while IFS= read -r file <&9; do
	[ -n "$file" ] || continue
	echo "Running $file"
	"$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_DOTFILES_DIR/$file" 9<&-
done 9<<EOF
$_selected_scripts
EOF
