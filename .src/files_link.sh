#!/usr/bin/env bash
_dotfiles_src_dir="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
. "$_dotfiles_src_dir/.dotfiles_env_source.sh"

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
            _link_files="$(find "$_dir" -maxdepth 1 -mindepth 1 -type f  -name "*$_files_link_file_name" -print 2> /dev/null || :)"

            if [ -n "$_link_files" ] ; then
                printf "%s\n" "$(basename "$_dir")"
                printf "|program| %s\n" "$(basename "$_dir")"
            fi
        done
        printf "%s\n" "$_shell_dirs" | while read -r _dir; do
            _link_files="$(find "$_dir" -maxdepth 1 -mindepth 1 -type f -name "*$_files_link_file_name" -print 2> /dev/null || :)"

            if [ -n "$_link_files" ] ; then
                printf "%s\n" "$(basename "$_dir")"
                printf "| shell | %s\n" "$(basename "$_dir")"
            fi
        done
    )"

    # check which have the files symlinked already and mark as selected
    # update _select to have labels
    # to mark as selected, change _select function to highlight selected and toggle selection when item selected.

    _program_paths="$(_.select "Select the programs you want to link files from" --with-labels "$_dirs_with_files_link_select_options")"

    echo "$_program_paths"
    exit
fi

while read -r _program_path; do
    if [ -d "$_program_path" ]; then
        _program_path="$(cd "$_program_path" || _.throw 1 "Couldn't open directory: $_program_path"; pwd)"
    elif [ -d "$_DOTFILES_DIR/programs/$_program_path" ]; then
        _program_path="$_DOTFILES_DIR/programs/$_program_path"
    elif [ -d "$_DOTFILES_DIR/shell/$_program_path" ]; then
        _program_path="$_DOTFILES_DIR/shell/$_program_path"
    else
        _.throw 1 "Unknown program $_program_path"
    fi

    _files_link_output="$(
        "$_program_path"/"$_files_link_file_name"
    )"

    while read -r _file_link_line; do
        _link_path="$_file_link_line"
        _link_dirname="$(dirname "$_link_path")"
        _link_name="$(basename "$_link_path")"
        _src_file_path="$_program_path/files/$_link_name"

        if [ ! -r "$_src_file_path" ]; then
            # shellcheck disable=SC2154
            printf "%s\n%s\n%s\n\n" \
                "Source file not found. Can't link." \
                "Source: $(_.style "$_src_file_path" "$_underline")" \
                "To:     $(_.style "$_link_path" "$_underline")"
            continue
        fi

        if [ -r "$_link_path" ] || [ -L "$_link_path" ]; then
            if _confirm "File $(_.style "$_link_name" "$_underline") already exists. Back it up and overwrite it?" "n"; then
                _backup_dir="$_program_path/backup"
                _backup_file_path="$_backup_dir/$_link_name"
                
                mkdir -p "$_backup_dir"
                if mv "$_link_path" "$_backup_file_path"; then
                    :
                else
                    printf "Backup failed. Aborting link overwrite %s\n\n" "$(_.style "$_link_path" "$_underline")"
                    continue
                fi
            else
                printf "Aborting link overwrite %s\n\n" "$(_.style "$_link_path" "$_underline")"
                continue
            fi
        fi

        printf "%s\n%s\n\n" \
            "Source: $_src_file_path" \
            "To:     $_link_path"
        
        if ln -s "$_src_file_path" "$_link_path"; then
            printf "Success linking: %s\n\n" "$(_.style "$_link_name" "$_underline")"
        else
            cat "$_backup_file_path" > "$_link_path"
            printf "Failed linking: %s\n\n" "$(_.style "$_link_name" "$_underline")"
        fi

    done <<< "$(printf "%s\n" "$_files_link_output")"
done <<< "$(printf "%s\n" "$_program_paths")"
