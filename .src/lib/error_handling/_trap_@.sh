if [ -z "${_trap_stack_position:-}" ]; then
	_trap_stack_position=0
fi

export _trap_stack_position=$((_trap_stack_position + 1))

# Reset _DOTFILES_SCRIPT so child processes don't inherit the parent's value.
# The dotfiles interpreter sets this after sourcing.
unset _DOTFILES_SCRIPT

if [ -z "${_TRAP_ERROR_FILE:-}" ]; then
	export _TRAP_ERROR_FILE="/tmp/_trap_err_$(date +%s)_$$"
fi

_trap_err_handled=0
_trap_exit_intentional=0

# Override exit so intentional `exit N` is distinguishable from set -e failures.
# set -e exits the shell internally without calling exit, so the flag stays 0.
if command -v builtin >/dev/null 2>&1; then
	exit() { _trap_exit_intentional=1; builtin exit "$@"; }
fi

# Single source of truth for formatting and printing the call stack.
# Reads raw entries from $_TRAP_ERROR_FILE (each line: "position|info")
# and prefixes them with "error stack |position| info".
_print_call_stack() {
	_ps_exit_code=$1

	_throw_default="$(printf "\n\033[31;1m[UNCAUGHT ERROR]\033[0m\n")"
	_throw=${_throw_error_message:-$_throw_default}

	{
		printf "%s\n" "$_throw"
		if [ -f "$_TRAP_ERROR_FILE" ]; then
			while IFS='|' read -r _pos _info; do
				[ -n "$_pos" ] && printf "error stack |%s| %s\n" "$_pos" "$_info"
			done < "$_TRAP_ERROR_FILE"
		fi
		printf "error stack |@| exit code %s\n" "$_ps_exit_code"
	} >&2
}

_trap_exit() {
	_exit_code=$1
	_lineno=$2
	_script=$3

	if [ "$_exit_code" != 0 ] && [ "$_trap_err_handled" = 0 ] && [ "$_trap_exit_intentional" = 0 ]; then
		_trap_err "$@"
	fi

	if _function_exists '_onexit'; then
		_onexit "$_exit_code" "$_lineno" "$_script"
	fi
}

_trap_err() {
	# Skip if already handled (by wrapper or earlier trap)
	if [ "$_trap_err_handled" -gt 0 ]; then return; fi
	_trap_err_handled=$((_trap_err_handled + 1))

	# POSIX (always present)
	_exit_code=$1
	_lineno=$2
	_script=$3
	# Bash-only progressive enhancements (may be empty in pure sh)
	_bash_source=${4:-}
	_bash_lineno=${5:-}

	# Bash-only enhancement: if the failure happened in a dot-sourced helper file,
	# push it as a deeper level (position+1) FIRST so it prints above the POSIX
	# entry as part of the natural stack ordering. _bash_source has the failing
	# file; _lineno (= $LINENO) is its line (may be unreliable inside functions).
	if [ -n "$_bash_source" ] && [ "$_bash_source" != "$_script" ]; then
		printf "%s|exit code %s at %s:%s\n" \
			"$((_trap_stack_position + 1))" "$_exit_code" "$_bash_source" "$_lineno" >> "$_TRAP_ERROR_FILE"
	fi

	# Primary entry: entry script + the line where the failing function was called.
	# Prefer _bash_lineno (BASH_LINENO[0], the actual call site in the entry script)
	# over $LINENO (which is the function definition line under bash inside funcs).
	printf "%s|exit code %s at %s:%s\n" \
		"$_trap_stack_position" "$_exit_code" "$_script" "${_bash_lineno:-$_lineno}" >> "$_TRAP_ERROR_FILE"

	# Only the root prints, and only if no one else has
	if [ "$_trap_stack_position" -eq 1 ] && [ ! -f "${_TRAP_ERROR_FILE}.printed" ]; then
		touch "${_TRAP_ERROR_FILE}.printed"
		_print_call_stack "$_exit_code"
	fi

	exit "$_exit_code"
}

_trap_interruption() {
	_exit_code=$1
	_lineno=$2
	_script=$3

	if [ "$_trap_stack_position" -eq 1 ]; then
		echo
		echo "INTERRUPTED"
		echo "======"
	fi
	if _function_exists '_oninterrupt'; then
		_oninterrupt "$_exit_code" "$_lineno" "$_script"
	fi

	exit "$_exit_code"
}

# trap '_trap_err $? $LINENO "${_DOTFILES_SCRIPT:-$0}" "" "" "$@"' ERR 2>/dev/null || :
trap '_trap_interruption $? $LINENO "${_DOTFILES_SCRIPT:-$0}" "" "" "$@"' INT HUP
trap '_trap_exit $? $LINENO "${_DOTFILES_SCRIPT:-$0}" "" "" "$@"' EXIT
