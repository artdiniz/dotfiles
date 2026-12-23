#!/usr/bin/env dotfiles

_program_paths="${1:-}"

_files_link_file_name="files_link.sh"

if [ -z "$_program_paths" ]; then
    _programs_dirs="$(
        find "$_DOTFILES_DIR"/programs -maxdepth 1 -mindepth 1 -type d -print0 | xargs -0 -I %% printf "%s\n" %%
    )"
    _shell_dirs="$(
        find "$_DOTFILES_DIR"/shell -maxdepth 1 -mindepth 1 -type d -print0 | xargs -0 -I %% printf "%s\n" %%
    )"

    _dirs_with_files_link_select_options="$(
        printf "%s\n" "$_programs_dirs" | while read -r _dir; do
            _link_files="$(find "$_dir" -maxdepth 1 -mindepth 1 -type f \( -name "files_link" -o -name "files_link.*" -o -name "*.files_link" -o -name "*.files_link.*" \) -print 2> /dev/null || :)"

            if [ -n "$_link_files" ] ; then
                printf "%s\n" "$(basename "$_dir")"
                printf "|program| %s\n" "$(basename "$_dir")"
            fi
        done
        printf "%s\n" "$_shell_dirs" | while read -r _dir; do
            _link_files="$(find "$_dir" -maxdepth 1 -mindepth 1 -type f \( -name "files_link" -o -name "files_link.*" -o -name "*.files_link" -o -name "*.files_link.*" \) -print 2> /dev/null || :)"

            if [ -n "$_link_files" ] ; then
                printf "%s\n" "$(basename "$_dir")"
                printf "| shell | %s\n" "$(basename "$_dir")"
            fi
        done
    )"

    # check which have the files symlinked already and mark as selected
    # update _select to have labels
    # to mark as selected, change _select function to highlight selected and toggle selection when item selected.

    _program_paths="$(_select "Select the programs you want to link files from" --with-labels "$_dirs_with_files_link_select_options")"

    echo "$_program_paths"
    exit
fi

while read -r _program_path; do
    if [ -d "$_program_path" ]; then
        _program_path="$(cd "$_program_path" || _throw 1 "Couldn't open directory: $_program_path"; pwd)"
    elif [ -d "$_DOTFILES_DIR/programs/$_program_path" ]; then
        _program_path="$_DOTFILES_DIR/programs/$_program_path"
    elif [ -d "$_DOTFILES_DIR/shell/$_program_path" ]; then
        _program_path="$_DOTFILES_DIR/shell/$_program_path"
    else
        _throw 1 "Unknown program $_program_path"
    fi

    _found_link_script=0
    for _link_script_path in "$_program_path"/*; do
        [ -f "$_link_script_path" ] || continue
        case ".${_link_script_path##*/}." in
            *.files_link.*) ;;
            *) continue ;;
        esac
        _found_link_script=1
        _script_output="$("$_DOTFILES_DIR/programs/.dotfiles/files/dotfiles" "$_link_script_path")"

        while IFS= read -r _file_link_line; do
            [ -n "$_file_link_line" ] || continue
            case "$_file_link_line" in
                *" -> "*)
                    _src_rel="${_file_link_line%% -> *}"
                    _link_path="${_file_link_line#* -> }"
                    _link_name="$(basename "$_link_path")"
                    _backup_rel="$_src_rel"
                    ;;
                *)
                    _link_path="$_file_link_line"
                    _link_name="$(basename "$_link_path")"
                    _src_rel="$_link_name"
                    _backup_rel="$_link_name"
                    ;;
            esac
            _src_file_path="$_program_path/files/$_src_rel"
            if [ ! -r "$_src_file_path" ] && [ -r "${_src_file_path}.private" ]; then
                _src_file_path="${_src_file_path}.private"
            fi
            _link_dirname="$(dirname "$_link_path")"

            if [ ! -r "$_src_file_path" ]; then
                printf "%s\n%s\n%s\n\n" \
                    "Source file not found. Can't link." \
                    "Source: $(_style "$_src_file_path" fg_underline)" \
                    "To:     $(_style "$_link_path" fg_underline)"
                continue
            fi

            if [ -L "$_link_path" ] && [ "$(readlink "$_link_path")" = "$_src_file_path" ]; then
                printf "Already linked: %s\n\n" "$(_style "$_link_path" fg_underline)"
                continue
            fi

            _backup_file_path=""
            if [ -r "$_link_path" ] || [ -L "$_link_path" ]; then
                if _confirm "File $(_style "$_link_name" fg_underline) already exists. Back it up and overwrite it?" "n"; then
                    _backup_dir="$_program_path/backup"
                    _backup_file_path="$_backup_dir/$_backup_rel"
                    
                    mkdir -p "$(dirname "$_backup_file_path")"
                    if mv "$_link_path" "$_backup_file_path"; then
                        :
                    else
                        printf "Backup failed. Aborting link overwrite %s\n\n" "$(_style "$_link_path" fg_underline)"
                        continue
                    fi
                else
                    printf "Aborting link overwrite %s\n\n" "$(_style "$_link_path" fg_underline)"
                    continue
                fi
            fi

            printf "%s\n%s\n\n" \
                "Source: $_src_file_path" \
                "To:     $_link_path"
            
            mkdir -p "$_link_dirname"
            if ln -s "$_src_file_path" "$_link_path"; then
                printf "Success linking: %s\n\n" "$(_style "$_link_name" fg_underline)"
            else
                if [ -n "$_backup_file_path" ] && [ -r "$_backup_file_path" ]; then
                    cat "$_backup_file_path" > "$_link_path"
                fi
                printf "Failed linking: %s\n\n" "$(_style "$_link_name" fg_underline)"
            fi

        done <<EOF
$_script_output
EOF
    done

    if [ "$_found_link_script" -eq 0 ]; then
        _throw 1 "No files_link script found in $_program_path"
    fi
done <<EOF
$_program_paths
EOF
