#!/usr/bin/env dotfiles

_SCRIPT_PATH="$(dirname "$BASH_SOURCE")"
if "$_SCRIPT_PATH/_json_utils.js.sh" "$@"; then
    exit 0
else
    exit $?
fi
