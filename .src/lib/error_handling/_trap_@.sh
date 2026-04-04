if [ -z "${_trap_stack_position:-}" ]; then
	_trap_stack_position=0
fi

export _trap_stack_position=$((_trap_stack_position + 1))

if [ -z "${_TRAP_ERROR_FILE:-}" ]; then
	export _TRAP_ERROR_FILE="/tmp/_trap_err_$(date +%s)_$$"
fi

_trap_err_handled=0

_.trap_exit() {
	_exit_code=$1
	_lineno=$2
	_script=$3

	if [ "$_exit_code" != 0 ] && [ "$_trap_err_handled" = 0 ]; then
		_.trap_err "$@"
	fi

	if _.function_exists '_.onexit'; then
		_.onexit "$_exit_code" "$_lineno" "$_script"
	fi
}

_.trap_err() {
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

	_throw_error_message_default="$(printf "\n%s\n" "$(_.style "[UNCAUGHT ERROR]" fg_red fg_bold)" 2>/dev/null || printf "\n[UNCAUGHT ERROR]\n")"
	_throw_error_message=${_throw_error_message:-$_throw_error_message_default}

	# Write this level's entry to the shared stack file (skip if this position already has an entry)
	if ! grep -q "^error stack |$_trap_stack_position|" "$_TRAP_ERROR_FILE" 2>/dev/null; then
		printf "%s" "$_error_stack_message" >> "$_TRAP_ERROR_FILE"
	fi

	if _.function_exists '_onerror'; then
		_onerror "$_throw_error_message" "$_exit_code" "$_lineno" "$_script"
	elif [ "$_trap_stack_position" -eq 1 ] && [ ! -f "${_TRAP_ERROR_FILE}.printed" ]; then
		touch "${_TRAP_ERROR_FILE}.printed"
		_full_stack="$(cat "$_TRAP_ERROR_FILE" 2>/dev/null)"
		_.log printf "%s\n" "$_throw_error_message" "$_full_stack"
		exit "$_exit_code"
	else
		exit "$_exit_code"
	fi
}

_.trap_interruption() {
	_exit_code=$1
	_lineno=$2
	_script=$3

	if [ "$_trap_stack_position" -eq 1 ]; then
		echo
		echo "INTERRUPTED"
		echo "======"
	fi
	if _.function_exists '_.oninterrupt'; then
		_.oninterrupt "$_exit_code" "$_lineno" "$_script"
	fi

	exit "$_exit_code"
}

trap '_.trap_err $? $LINENO "$0" "$@"' ERR 2>/dev/null || :
trap '_.trap_interruption $? $LINENO "$0" "$@"' INT HUP
trap '_.trap_exit $? $LINENO "$0" "$@"' EXIT
