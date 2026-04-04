
_.unstyle() {
  # Define the ASCII Escape character (0x1B hex, \033 octal)
  ESC=$(printf '\033')

  # Regex to match common ANSI CSI (Control Sequence Introducer) sequences:
  # This broadly covers SGR (colors), cursor movement, erase in display/line, etc.
  # It does NOT cover all possible ANSI sequences (like OSC), but covers the vast majority
  # of sequences found in terminal output for formatting.
  ANSI_CSI_REGEX="${ESC}\[[0-9;]*[ -/]*[@-~]"

  local _string_arg=${1:-}

  # Check if a string argument was provided
  if [ -z "$_string_arg" ]; then
    # If no argument, read from stdin (allows piping)
    # cat - reads all of stdin and pipes it directly to sed
    cat - | sed -E "s/$ANSI_CSI_REGEX//g"
  else
    # Print the input string and pipe it to sed for substitution
    # 'sed -E' for Extended Regular Expressions is a common extension to POSIX sed.
    # 's/pattern//g' replaces all occurrences of the pattern with nothing (removes them).
    printf '%s' "$_string_arg" | sed -E "s/$ANSI_CSI_REGEX//g"
  fi
}
