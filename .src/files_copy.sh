#!/usr/bin/env dotfiles

_program_path="$1"

if [ -d "$_program_path" ]; then
	_program_path="$(cd "$_program_path" || exit 1; pwd)"
elif [ -d "$_DOTFILES_DIR/programs/$_program_path" ]; then
	_program_path="$_DOTFILES_DIR/programs/$_program_path"
elif [ -d "$_DOTFILES_DIR/shell/$_program_path" ]; then
	_program_path="$_DOTFILES_DIR/shell/$_program_path"
else
	_throw 1 "Unknown program $_program_path"
fi

_copy_scripts="$(_find_action_scripts "$_program_path" files_copy)"
if [ -z "$_copy_scripts" ]; then
	_throw 1 "No files_copy script found in $_program_path"
fi

while IFS= read -r _copy_script_path <&9; do
	[ -n "$_copy_script_path" ] || continue
	_files_copy_output="$(
		"$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_copy_script_path" 9<&-
	)"

	while IFS= read -r _files_copy_line; do
		[ -n "$_files_copy_line" ] || continue
		_src_file_path="$_program_path/files/$(basename "$_files_copy_line")"

		if [ ! -r "$_src_file_path" ]; then
			printf "%s\n%s\n%s\n\n" \
				"Source file not found. Can't copy" \
				"Source: $(_style "$_src_file_path" fg_underline)" \
				"To:     $(_style "$_files_copy_line" fg_underline)"
			continue
		fi

		_target_file_path="$_files_copy_line"
		_target_file_name="$(basename "$_target_file_path")"
		_backup_file_path=""

		if [ -r "$_target_file_path" ] || [ -L "$_target_file_path" ]; then
			if _confirm "File $(_style "$_target_file_name" fg_underline) already exists. Back it up and overwrite it?" "n"; then
				_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"

				mkdir -p "$(dirname "$_backup_file_path")"
				if cp -f "$_target_file_path" "$_backup_file_path"; then
					:
				else
					printf 'Backup failed. Aborting copy overwrite %s\n\n' "$(_style "$_target_file_path" fg_underline)"
					continue
				fi
			else
				printf 'Aborting copy overwrite %s\n\n' "$(_style "$_target_file_path" fg_underline)"
				continue
			fi
		fi

		printf "%s\n%s\n\n" \
			"Copying: $_src_file_path" \
			"To:      $_target_file_path"

		mkdir -p "$(dirname "$_target_file_path")"
		if cat "$_src_file_path" > "$_target_file_path"; then
			printf 'Success copying: %s\n\n' "$(_style "$_target_file_name" fg_underline)"
		else
			if [ -n "$_backup_file_path" ] && [ -r "$_backup_file_path" ]; then
				cat "$_backup_file_path" > "$_target_file_path"
			fi
			printf 'Failed copying: %s\n\n' "$(_style "$_target_file_name" fg_underline)"
		fi

	done <<EOF_LINES
$_files_copy_output
EOF_LINES
done 9<<EOF_SCRIPTS
$_copy_scripts
EOF_SCRIPTS

