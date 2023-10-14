_SCRIPT_PATH="$(_get_script_path)"

_extensions_file_path="$_SCRIPT_PATH/files/extensions.txt"

extensions="$(cat "$_extensions_file_path")"

_.log echo
_.log echo "Installing VSCode extensions"
_.log echo
_.log echo "$extensions"

if _.log _confirm "Confirm?" "n"; then
    for extension in $extensions; do
        _DOTFILES_STRICT_MODE=0 code --install-extension "$extension"
    done
else
    echo "Skipped installing"
fi

