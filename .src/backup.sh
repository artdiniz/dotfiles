#!/bin/sh
if [ -z "${_DOTFILES_HAS_ENV:-}" ]; then
	_dotfiles_src_dir="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
	exec "$_dotfiles_src_dir/../programs/.dotfiles/files/dotfiles" "$_dotfiles_src_dir/$(basename -- "$0")" "$@"
fi

_backup_usage() {
	cat <<'EOF'
Usage: backup.sh [create] <program>
       backup.sh restore <program>
       backup.sh -h | --help
EOF
}

case "${1:-}" in
	-h|--help)
		_backup_usage
		exit 0
		;;
	create|restore)
		if [ "$#" -ne 2 ] || [ -z "$2" ]; then
			_backup_usage >&2
			exit 2
		fi
		_backup_mode="$1"
		_program_arg="$2"
		;;
	""|-*)
		_backup_usage >&2
		exit 2
		;;
	*)
		if [ "$#" -ne 1 ]; then
			_backup_usage >&2
			exit 2
		fi
		_backup_mode="create"
		_program_arg="$1"
		;;
esac

if [ -d "$_program_arg" ]; then
	_program_path="$(CDPATH='' cd -P -- "$_program_arg" || exit 1; pwd -P)"
elif [ -d "$_DOTFILES_DIR/programs/$_program_arg" ]; then
	_program_path="$_DOTFILES_DIR/programs/$_program_arg"
elif [ -d "$_DOTFILES_DIR/shell/$_program_arg" ]; then
	_program_path="$_DOTFILES_DIR/shell/$_program_arg"
elif [ -d "$_DOTFILES_DIR/$_program_arg" ]; then
	_program_path="$_DOTFILES_DIR/$_program_arg"
else
	_throw 1 "Unknown program $_program_arg"
fi

_nl='
'

_backup_mod_handler_for() {
	case "$(file -b --mime-type "$1" | sed 's/\//_/g')" in
		application_json) printf '%s\n' "_json_utils" ;;
	esac
}

_is_same_file() {
	[ "$1" = "$2" ] && return 0
	[ -e "$1" ] && [ -e "$2" ] || return 1
	_isf_d1="$(CDPATH='' cd -P -- "$(dirname -- "$1")" 2>/dev/null && pwd -P)" || return 1
	_isf_d2="$(CDPATH='' cd -P -- "$(dirname -- "$2")" 2>/dev/null && pwd -P)" || return 1
	[ "$_isf_d1/$(basename -- "$1")" = "$_isf_d2/$(basename -- "$2")" ]
}

_backup_copy_file() {
	mkdir -p "$(dirname -- "$2")"
	cp -f "$1" "$2"
	printf 'Backed up: %s -> %s\n' "$(_style "$1" fg_underline)" "$2"
}

_restore_full_file() {
	mkdir -p "$(dirname -- "$2")"
	if [ -L "$2" ]; then
		rm -f "$2"
	fi
	if [ -L "$1" ]; then
		cp -fP "$1" "$2"
	else
		cp -f "$1" "$2"
	fi
	printf 'Restored: %s -> %s\n' "$1" "$(_style "$2" fg_underline)"
}

_line_in_list() {
	_lil_needle="$1"
	_lil_haystack="$2"
	[ -n "$_lil_haystack" ] || return 1
	while IFS= read -r _lil_item; do
		[ "$_lil_item" = "$_lil_needle" ] && return 0
	done <<EOF_LIST
$_lil_haystack
EOF_LIST
	return 1
}

_parse_link_line() {
	case "$1" in
		*" -> "*)
			_src_rel="${1%% -> *}"
			_target_file_path="${1#* -> }"
			;;
		*)
			_target_file_path="$1"
			_src_rel="$(basename -- "$_target_file_path")"
			;;
	esac
}

_backup_create() {
	_link_scripts="$(_find_action_scripts "$_program_path" files_link)"
	_copy_scripts="$(_find_action_scripts "$_program_path" files_copy)"
	_modify_scripts="$(_find_action_scripts "$_program_path" files_modify)"
	_custom_backup_scripts="$(_find_action_scripts "$_program_path" backup)"

	if [ -z "$_link_scripts" ] && [ -z "$_copy_scripts" ] && [ -z "$_modify_scripts" ] && [ -z "$_custom_backup_scripts" ]; then
		_throw 1 "No backup or files_* scripts found in $_program_path"
	fi

	while IFS= read -r _script_path <&9; do
		[ -n "$_script_path" ] || continue
		_script_output="$("$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_script_path" 9<&-)"

		while IFS= read -r _line <&8; do
			[ -n "$_line" ] || continue
			_parse_link_line "$_line"
			if [ -L "$_target_file_path" ]; then
				_src_file_path="$_program_path/files/$_src_rel"
				if [ ! -r "$_src_file_path" ] && [ -r "${_src_file_path}.private" ]; then
					_src_file_path="${_src_file_path}.private"
				fi
				_link_dest="$(readlink "$_target_file_path")"
				case "$_link_dest" in
					/*) ;;
					*) _link_dest="$(dirname -- "$_target_file_path")/$_link_dest" ;;
				esac
				if _is_same_file "$_link_dest" "$_src_file_path"; then
					printf 'Skipping already-linked: %s\n' "$(_style "$_target_file_path" fg_underline)"
					continue
				fi
			fi
			if [ ! -f "$_target_file_path" ] || [ ! -r "$_target_file_path" ]; then
				continue
			fi
			_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"
			_backup_copy_file "$_target_file_path" "$_backup_file_path"
		done 8<<EOF_LINES
$_script_output
EOF_LINES
	done 9<<EOF_SCRIPTS
$_link_scripts
EOF_SCRIPTS

	while IFS= read -r _script_path <&9; do
		[ -n "$_script_path" ] || continue
		_script_output="$("$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_script_path" 9<&-)"

		while IFS= read -r _target_file_path <&8; do
			[ -n "$_target_file_path" ] || continue
			if [ ! -f "$_target_file_path" ] || [ ! -r "$_target_file_path" ]; then
				continue
			fi
			_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"
			_backup_copy_file "$_target_file_path" "$_backup_file_path"
		done 8<<EOF_LINES
$_script_output
EOF_LINES
	done 9<<EOF_SCRIPTS
$_copy_scripts
EOF_SCRIPTS

	while IFS= read -r _script_path <&9; do
		[ -n "$_script_path" ] || continue
		_script_output="$("$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_script_path" 9<&-)"

		while IFS= read -r _target_file_path <&8; do
			[ -n "$_target_file_path" ] || continue
			if [ ! -f "$_target_file_path" ] || [ ! -r "$_target_file_path" ]; then
				continue
			fi
			_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"
			_backup_copy_file "$_target_file_path" "$_backup_file_path"

			_files_mod_handler="$(_backup_mod_handler_for "$_target_file_path")"
			if [ -n "$_files_mod_handler" ] && [ -d "$_program_path/files" ]; then
				_target_file_name="$(basename -- "$_target_file_path")"
				_src_files_paths="$(find "$_program_path/files/" -type f -name "${_target_file_name}.*")"

				while IFS= read -r _src_file_path <&7; do
					[ -n "$_src_file_path" ] && [ -r "$_src_file_path" ] || continue
					_src_file_name="$(basename -- "$_src_file_path")"
					_target_prop_path="${_src_file_name#"${_target_file_name}."}"
					_backup_file_path_with_prop="${_backup_file_path}${_target_prop_path:+.}${_target_prop_path}"
					_prop_read_rc=0
					_existing_prop_value="$("$_files_mod_handler" read "$(cat "$_target_file_path")" "$_target_prop_path" 2>/dev/null || exit $?)" || _prop_read_rc=$?
					if [ "$_prop_read_rc" -eq 0 ]; then
						printf '%s\n' "$_existing_prop_value" > "$_backup_file_path_with_prop"
						printf 'Backed up prop: %s@%s -> %s\n' "$_target_file_name" "$_target_prop_path" "$_backup_file_path_with_prop"
					elif [ "$_prop_read_rc" -eq 127 ]; then
						: > "$_backup_file_path_with_prop"
						printf 'Recorded absent prop: %s@%s -> %s\n' "$_target_file_name" "$_target_prop_path" "$_backup_file_path_with_prop"
					fi
				done 7<<EOF_SRCS
$_src_files_paths
EOF_SRCS
			fi
		done 8<<EOF_LINES
$_script_output
EOF_LINES
	done 9<<EOF_SCRIPTS
$_modify_scripts
EOF_SCRIPTS

	if [ -n "$_custom_backup_scripts" ]; then
		"$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_DOTFILES_DIR/.src/.dotfiles_run_prefixed.sh" backup "$_program_path"
	fi
}

_backup_restore() {
	if [ ! -d "$_program_path/backup" ]; then
		_throw 1 "No backup directory found in $_program_path"
	fi

	_link_scripts="$(_find_action_scripts "$_program_path" files_link)"
	_copy_scripts="$(_find_action_scripts "$_program_path" files_copy)"
	_modify_scripts="$(_find_action_scripts "$_program_path" files_modify)"

	if [ -z "$_link_scripts" ] && [ -z "$_copy_scripts" ] && [ -z "$_modify_scripts" ]; then
		_throw 1 "No files_link, files_copy, or files_modify script found in $_program_path"
	fi

	_declared_backup_paths=""
	_modify_targets=""
	_found_any_backup=0

	while IFS= read -r _script_path <&9; do
		[ -n "$_script_path" ] || continue
		_script_output="$("$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_script_path" 9<&-)"

		while IFS= read -r _line <&8; do
			[ -n "$_line" ] || continue
			_parse_link_line "$_line"
			_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"
			_declared_backup_paths="${_declared_backup_paths}${_declared_backup_paths:+$_nl}${_backup_file_path}"
			_restore_target="/${_backup_file_path#"$_program_path/backup/"}"
			if [ -f "$_backup_file_path" ] || [ -L "$_backup_file_path" ]; then
				_found_any_backup=1
				if _confirm "Restore backup to $(_style "$_restore_target" fg_underline)?" "n"; then
					_restore_full_file "$_backup_file_path" "$_restore_target"
				fi
			fi
		done 8<<EOF_LINES
$_script_output
EOF_LINES
	done 9<<EOF_SCRIPTS
$_link_scripts
EOF_SCRIPTS

	while IFS= read -r _script_path <&9; do
		[ -n "$_script_path" ] || continue
		_script_output="$("$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_script_path" 9<&-)"

		while IFS= read -r _target_file_path <&8; do
			[ -n "$_target_file_path" ] || continue
			_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"
			_declared_backup_paths="${_declared_backup_paths}${_declared_backup_paths:+$_nl}${_backup_file_path}"
			_restore_target="/${_backup_file_path#"$_program_path/backup/"}"
			if [ -f "$_backup_file_path" ] || [ -L "$_backup_file_path" ]; then
				_found_any_backup=1
				if _confirm "Restore backup to $(_style "$_restore_target" fg_underline)?" "n"; then
					_restore_full_file "$_backup_file_path" "$_restore_target"
				fi
			fi
		done 8<<EOF_LINES
$_script_output
EOF_LINES
	done 9<<EOF_SCRIPTS
$_copy_scripts
EOF_SCRIPTS

	while IFS= read -r _script_path <&9; do
		[ -n "$_script_path" ] || continue
		_script_output="$("$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_script_path" 9<&-)"

		while IFS= read -r _target_file_path <&8; do
			[ -n "$_target_file_path" ] || continue
			_backup_file_path="$(_backup_path "$_program_path" "$_target_file_path")"
			if ! _line_in_list "$_backup_file_path" "$_modify_targets"; then
				_modify_targets="${_modify_targets}${_modify_targets:+$_nl}${_backup_file_path}"
			fi
			if ! _line_in_list "$_backup_file_path" "$_declared_backup_paths"; then
				_declared_backup_paths="${_declared_backup_paths}${_declared_backup_paths:+$_nl}${_backup_file_path}"
			fi
		done 8<<EOF_LINES
$_script_output
EOF_LINES
	done 9<<EOF_SCRIPTS
$_modify_scripts
EOF_SCRIPTS

	while IFS= read -r _backup_file_path <&9; do
		[ -n "$_backup_file_path" ] || continue
		_restore_target="/${_backup_file_path#"$_program_path/backup/"}"

		_has_full_backup=0
		if [ -f "$_backup_file_path" ] || [ -L "$_backup_file_path" ]; then
			_has_full_backup=1
		fi

		_prop_backups=""
		for _prop_entry in "${_backup_file_path}".*; do
			[ -f "$_prop_entry" ] || continue
			if _line_in_list "$_prop_entry" "$_declared_backup_paths"; then
				continue
			fi
			_prop_backups="${_prop_backups}${_prop_backups:+$_nl}${_prop_entry}"
		done

		if [ "$_has_full_backup" -eq 0 ] && [ -z "$_prop_backups" ]; then
			printf 'No backup found for %s\n' "$(_style "$_restore_target" fg_underline)"
			continue
		fi

		_found_any_backup=1
		_did_prop_restore=0

		if [ -n "$_prop_backups" ] && [ -r "$_restore_target" ]; then
			_files_mod_handler="$(_backup_mod_handler_for "$_restore_target")"
			if [ -n "$_files_mod_handler" ]; then
				_prop_backups="$(printf '%s\n' "$_prop_backups" | sort)"
				while IFS= read -r _prop_backup_path <&8; do
					[ -n "$_prop_backup_path" ] || continue
					_prop_path="${_prop_backup_path#"${_backup_file_path}."}"
					if [ -s "$_prop_backup_path" ]; then
						if _confirm "Restore property $(_style "$_prop_path" fg_cyan) in $(_style "$_restore_target" fg_underline)?" "n"; then
							if _modified_content="$("$_files_mod_handler" write "$(cat "$_restore_target")" "$_prop_path" "$(cat "$_prop_backup_path")" || exit $?)"; then
								printf '%s\n' "$_modified_content" > "$_restore_target"
								_did_prop_restore=1
								printf 'Restored prop: %s@%s\n' "$(basename -- "$_restore_target")" "$_prop_path"
							else
								printf 'Failed restoring prop: %s@%s\n' "$(basename -- "$_restore_target")" "$_prop_path"
							fi
						fi
					else
						if _confirm "Delete property $(_style "$_prop_path" fg_cyan) from $(_style "$_restore_target" fg_underline) (absent before backup)?" "n"; then
							if _modified_content="$("$_files_mod_handler" write "$(cat "$_restore_target")" "$_prop_path" || exit $?)"; then
								printf '%s\n' "$_modified_content" > "$_restore_target"
								_did_prop_restore=1
								printf 'Deleted prop: %s@%s\n' "$(basename -- "$_restore_target")" "$_prop_path"
							else
								printf 'Failed deleting prop: %s@%s\n' "$(basename -- "$_restore_target")" "$_prop_path"
							fi
						fi
					fi
				done 8<<EOF_PROPS
$_prop_backups
EOF_PROPS
			fi
		fi

		if [ "$_did_prop_restore" -eq 0 ] && [ "$_has_full_backup" -eq 1 ]; then
			if _confirm "Restore full file backup to $(_style "$_restore_target" fg_underline)?" "n"; then
				_restore_full_file "$_backup_file_path" "$_restore_target"
			fi
		fi
	done 9<<EOF_MODIFY
$_modify_targets
EOF_MODIFY

	if [ "$_found_any_backup" -eq 0 ]; then
		printf 'No matching backups found in %s/backup\n' "$_program_path"
	fi
}

case "$_backup_mode" in
	create) _backup_create ;;
	restore) _backup_restore ;;
esac
