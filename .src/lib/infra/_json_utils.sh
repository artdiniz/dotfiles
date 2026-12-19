#!/usr/bin/env dotfiles

_SCRIPT_PATH="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
if "$_SCRIPT_PATH/_json_utils.js.sh" "$@"; then
    exit 0
else
    exit $?
fi
