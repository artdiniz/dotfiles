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

_modify_scripts="$(_find_action_scripts "$_program_path" files_modify)"
if [ -z "$_modify_scripts" ]; then
	_throw 1 "No files_modify script found in $_program_path"
fi

while IFS= read -r _modify_script_path <&9; do
	[ -n "$_modify_script_path" ] || continue
	if [ ! -x "$_modify_script_path" ]; then
		chmod +x "$_modify_script_path"
	fi

	_files_modify_output="$(
		"$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_modify_script_path" 9<&-
	)"

	while IFS= read -r _files_modify_line; do
		[ -n "$_files_modify_line" ] || continue
		if [ ! -r "$_files_modify_line" ]; then
			printf "%s\n\n" "Target file not found: $(_style "$_files_modify_line" fg_underline)"
			continue
		fi

		_target_file_path="$_files_modify_line"
		_target_file_name="$(basename "$_target_file_path")"
		_target_file_extension="$(file -b --mime-type "$_target_file_path" | sed 's/\//_/g')"
		[ -d "$_program_path/files" ] || continue
		_src_files_paths="$(find "$_program_path/files/" -type f -name "${_target_file_name}.*")"

		while IFS= read -r _src_file_path; do
			[ -n "$_src_file_path" ] || continue
			if [ ! -r "$_src_file_path" ]; then
				printf "%s\n\n" "Source file not found. Can't get modifications from $(_style "$_src_file_path" fg_underline)"
				continue
			fi

			_src_file_name="$(basename "$_src_file_path")"
			_target_prop_path="${_src_file_name#"${_target_file_name}."}"

			if [ ! -r "$_target_file_path" ]; then
				_log printf "%s\n\n%s\n%s\n%s\n%s\n\n" \
					"Target file not found. Can't modify $(_style "$_target_file_path" fg_underline)" \
					"Source File: '$_src_file_path'" \
					"Target File: '$_target_file_path'" \
					"Target Prop: '$_target_prop_path'" \
					"Extension: '$_target_file_extension'"

				continue
			fi

			case "$_target_file_extension" in
				application_json) _files_mod_handler="_json_utils" ;;
				*) _files_mod_handler="" ;;
			esac
			if [ -z "$_files_mod_handler" ]; then
				_log printf "%s\n\n%s\n%s\n%s\n%s\n\n" \
					"Not a supported file extension for modification:" \
					"Source File: '$_src_file_path'" \
					"Target File: '$_target_file_path'" \
					"Target Prop: '$_target_prop_path'" \
					"Extension: '$_target_file_extension'"

				continue
			fi

			_backup_file_path=""

			_log printf "%s\n%s\n%s\n%s\n\n" \
				"Handler:      $_files_mod_handler" \
				"Copying:      $(_parse_to_path_with_tilde "$_src_file_path")" \
				"Target file:  $(_parse_to_path_with_tilde "$_target_file_path")" \
				"Target prop:  $_target_prop_path"

			if [ -r "$_target_file_path" ] || [ -L "$_target_file_path" ]; then
				if _confirm "File $(_style "$_target_file_name" fg_underline) already exists. Back it up and overwrite it?" "n"; then
					_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"
					_backup_file_path_with_prop="${_backup_file_path}${_target_prop_path:+.}${_target_prop_path}"

					mkdir -p "$(dirname "$_backup_file_path")"
					if cp -f "$_target_file_path" "$_backup_file_path"; then
						_prop_read_rc=0
						_existing_prop_value="$("$_files_mod_handler" read "$(cat "$_target_file_path")" "$_target_prop_path" 2>/dev/null || exit $?)" || _prop_read_rc=$?
						if [ "$_prop_read_rc" -eq 0 ]; then
							printf '%s\n' "$_existing_prop_value" > "$_backup_file_path_with_prop"
						elif [ "$_prop_read_rc" -eq 127 ]; then
							: > "$_backup_file_path_with_prop"
						fi
					else
						_log printf 'Backup failed. Aborting mod overwrite %s\n\n' "$(_style "$_target_file_path" fg_underline)"
						continue
					fi
				else
					_log printf 'Aborting mod overwrite %s\n\n' "$(_style "$_target_file_path" fg_underline)"
					continue
				fi
			fi

			if _modified_content="$("$_files_mod_handler" write "$(cat "$_target_file_path")" "$_target_prop_path" "$(cat "$_src_file_path")" || exit $?)"; then
				printf '%s\n' "$_modified_content" > "$_target_file_path"
				_log printf 'Success modifying: %s%s%s\n\n' "$_target_file_name" "$(_style "@" fg_cyan fg_bold)" "$_target_prop_path"
			else
				if [ -n "$_backup_file_path" ] && [ -r "$_backup_file_path" ]; then
					cat "$_backup_file_path" > "$_target_file_path"
				fi
				_log printf 'Failed modifying: %s%s%s\n\n' "$_target_file_name" "$(_style "@" fg_cyan fg_bold)" "$_target_prop_path"
			fi
		done <<EOF_SRCS
$_src_files_paths
EOF_SRCS
	done <<EOF_LINES
$_files_modify_output
EOF_LINES
done 9<<EOF_SCRIPTS
$_modify_scripts
EOF_SCRIPTS

