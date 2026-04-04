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
	_trap_err_handled=$((_trap_err_handled + 1))
	_exit_code=$1
	_lineno=$2
	_script=$3

	_error_stack_message="error stack |$_trap_stack_position| exit code $_exit_code at $_script:$_lineno
"
	if [ "$_trap_stack_position" -eq 1 ]; then
		_error_stack_message="${_error_stack_message}error stack |@| exit code $_exit_code
"
	fi

	_throw_error_message_default="$(printf "\n%s\n" "$(_style "[UNCAUGHT ERROR]" fg_red fg_bold)" 2>/dev/null || printf "\n[UNCAUGHT ERROR]\n")"
	_throw_error_message=${_throw_error_message:-$_throw_error_message_default}

	# Write this level's entry to the shared stack file
	if ! grep -q "^error stack |$_trap_stack_position|" "$_TRAP_ERROR_FILE" 2>/dev/null; then
		printf "%s" "$_error_stack_message" >> "$_TRAP_ERROR_FILE"
	fi

	if _function_exists '_onerror'; then
		_onerror "$_throw_error_message" "$_exit_code" "$_lineno" "$_script"
	elif [ "$_trap_stack_position" -eq 1 ] && [ ! -f "${_TRAP_ERROR_FILE}.printed" ]; then
		touch "${_TRAP_ERROR_FILE}.printed"
		_full_stack="$(cat "$_TRAP_ERROR_FILE" 2>/dev/null)"
		_log printf "%s\n" "$_throw_error_message" "$_full_stack"
		exit "$_exit_code"
	else
		exit "$_exit_code"
	fi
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

trap '_trap_err $? $LINENO "${_DOTFILES_SCRIPT:-$0}" "$@"' ERR 2>/dev/null || :
trap '_trap_interruption $? $LINENO "${_DOTFILES_SCRIPT:-$0}" "$@"' INT HUP
trap '_trap_exit $? $LINENO "${_DOTFILES_SCRIPT:-$0}" "$@"' EXIT
