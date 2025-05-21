# https://stackoverflow.com/questions/2829613/how-do-you-tell-if-a-string-contains-another-string-in-posix-sh

function _string_contains {
    string="$1"
    substring="$2"
    if [ "${string#*$substring}" != "$string" ]; then
        return 0    # $substring is in $string
    else
        return 1    # $substring is not in $string
    fi
}

function _string_starts_with {
    string="$1"
    substring="$2"
    if [ "${string#$substring}" != "$string" ]; then
        return 0    # $substring is in $string
    else
        return 1    # $substring is not in $string
    fi
}

function _string_ends_with {
    string="$1"
    substring="$2"
    if [ "${string%$substring}" != "$string" ]; then
        return 0    # $substring is in $string
    else
        return 1    # $substring is not in $string
    fi
}

_string_padding_end() {
  # Check if the correct number of arguments is provided
  if [ $# -ne 2 ]; then
    printf "%s\n" "Usage: pad_string_end <string> <desired_size>" >&2
    return 1
  fi

  _string="$1"
  _desired_size="$2"

  # Validate that desired_size is a positive integer
  # Use expr for POSIX-compliant integer check
  expr "$_desired_size" + 1 >/dev/null 2>&1
  if [ $? -ne 0 ] || [ "$_desired_size" -lt 0 ]; then
    printf "%s\n" "Error: Desired size must be a non-negative integer." >&2
    return 1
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
}

function _string_length_with_escapes {
  if [ $# -eq 0 ]; then
    printf "%s\n" "Usage: _string_length_with_escapes <string>" >&2
    return 1
  fi

  # Use printf %b to interpret escape sequences.
  # Then pipe to awk to get the length of the resulting string.
  # awk's length() function counts characters, which is generally
  # what's desired when dealing with interpreted strings, including
  # multi-byte characters if your awk supports it and locale is set.
  printf "%b" "$1" | awk '{ print length($0) }'
}

function _string_trim {
  # Check if an argument was provided
  if [ -z "$1" ]; then
    # If no argument, print an empty string
    printf "%s\n" ""
    return 0
  fi

  local s="$1"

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
}
