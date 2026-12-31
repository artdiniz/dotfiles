#!/usr/bin/env dotfiles

if command -v code >/dev/null 2>&1; then
    exit
fi

_vscode_binary_path=""

if _is_macos; then
    _vscode_binary_path="/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"
fi

if [ -n "$_vscode_binary_path" ]; then
    mkdir -p /usr/local/bin
    ln -s "$_vscode_binary_path" /usr/local/bin/code
fi
