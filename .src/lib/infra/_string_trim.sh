#!/usr/bin/env dotfiles
# Check if an argument was provided
if [ -z "$1" ]; then
  # If no argument, print an empty string
  printf "%s\n" ""
  exit 0
fi

s="$1"

# Remove leading whitespace (spaces and tabs)
# Loop until no leading spaces or tabs are found.
while :; do
  case "$s" in
    " "*) s="${s# }" ;; # Remove a leading space
    "	"*) s="${s#	}" ;; # Remove a leading tab
    *) break ;; # No more leading spaces or tabs, exit loop
  esac
done

# Remove trailing whitespace (spaces and tabs)
# Loop until no trailing spaces or tabs are found.
while :; do
  case "$s" in
    *" ") s="${s% }" ;; # Remove a trailing space
    *"	") s="${s%	}" ;; # Remove a trailing tab
    *) break ;; # No more trailing spaces or tabs, exit loop
  esac
done

printf "%s\n" "$s"
