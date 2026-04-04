#!/usr/bin/env dotfiles
# Check if the correct number of arguments is provided
if [ $# -ne 2 ]; then
  printf "%s\n" "Usage: pad_string_end <string> <desired_size>" >&2
  exit 1
fi

_string="$1"
_desired_size="$2"

# Validate that desired_size is a positive integer
# Use expr for POSIX-compliant integer check
expr "$_desired_size" + 1 >/dev/null 2>&1
if [ $? -ne 0 ] || [ "$_desired_size" -lt 0 ]; then
  printf "%s\n" "Error: Desired size must be a non-negative integer." >&2
  exit 1
fi

# Get the current length of the string
# ${#parameter} is standard in POSIX shell for string length
_current_length="${#_string}"

# Calculate the number of spaces needed
_spaces_needed=0
if [ "$_desired_size" -gt "$_current_length" ]; then
	_spaces_needed=$((_desired_size - _current_length))
fi

# Use printf to print the string followed by the required number of spaces
# %s prints the string
# %.s prints nothing, but combined with a field width and argument,
# it can create padding. However, a simpler way is to print the string
# and then print the required number of spaces explicitly.
# A more elegant way using printf's width specifier:
# printf "%-${_desired_size}s" "$_string"
# This pads on the right to the desired width.

# Print the string, left-aligned, padded with spaces up to _desired_size width.
# If the string is longer than _desired_size, it will be printed fully.

printf "%s%-${_spaces_needed}s" "$_string" " "
