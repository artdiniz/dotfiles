#!/usr/bin/env dotfiles

# Read all of stdin into a variable, preserving trailing newlines.
# POSIX command substitution strips trailing newlines, so we append a
# sentinel byte 'x' before the strip happens, then remove it afterwards.
# This way any \n's at the end of the original input are preserved.
_csv_content="$(cat; printf x)"
_csv_content="${_csv_content%x}"

_caller_eval "$1" "$_csv_content"
