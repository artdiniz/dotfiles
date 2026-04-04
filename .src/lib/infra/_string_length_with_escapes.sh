#!/usr/bin/env dotfiles
if [ $# -eq 0 ]; then
  printf "%s\n" "Usage: _string_length_with_escapes <string>" >&2
  exit 1
fi

# Use printf %b to interpret escape sequences.
# Then pipe to awk to get the length of the resulting string.
# awk's length() function counts characters, which is generally
# what's desired when dealing with interpreted strings, including
# multi-byte characters if your awk supports it and locale is set.
printf "%b" "$1" | awk '{ print length($0) }'
