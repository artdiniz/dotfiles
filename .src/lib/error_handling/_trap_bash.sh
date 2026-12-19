# shellcheck shell=bash
_TRAP_SELF_FILE="${BASH_SOURCE[0]}"

_trap_push_caller_frames() {
	_tp_pcf_code="$1"
	_tp_pcf_fallback="${2:-${BASH_LINENO[1]:-0}}"
	if _trap_has_pid_frames "$$"; then
		unset _tp_pcf_code _tp_pcf_fallback
		return 0
	fi

	_tp_pcf_i=1
	_tp_pcf_pushed=0
	while [ "$_tp_pcf_i" -lt "${#BASH_SOURCE[@]}" ]; do
		_tp_pcf_src="${BASH_SOURCE[$_tp_pcf_i]:-}"
		if [ -n "$_tp_pcf_src" ] && [ "$_tp_pcf_src" != "$_TRAP_SELF_FILE" ] && [ "$_tp_pcf_src" != "$_DOTFILES_DIR/.src/lib/infra/_source.sh" ]; then
			_tp_pcf_line="${BASH_LINENO[$((_tp_pcf_i - 1))]:-0}"
			printf '%s|exit code %s at %s:%s\n' "$$" "$_tp_pcf_code" "$_tp_pcf_src" "$_tp_pcf_line" >> "$_TRAP_ERROR_FILE"
			_tp_pcf_pushed=1
		fi
		_tp_pcf_i=$((_tp_pcf_i + 1))
	done

	if [ "$_tp_pcf_pushed" -eq 0 ]; then
		printf '%s|exit code %s at %s:%s\n' "$$" "$_tp_pcf_code" "$0" "$_tp_pcf_fallback" >> "$_TRAP_ERROR_FILE"
	fi

	unset _tp_pcf_code _tp_pcf_fallback _tp_pcf_i _tp_pcf_pushed _tp_pcf_src _tp_pcf_line
}

_trap_err() {
	_tp_err_code="$1"
	_tp_err_lineno="$2"

	if [ "${_trap_suppress_source_return:-0}" = "1" ]; then
		# shellcheck disable=SC2016
		case "${BASH_COMMAND:-}" in
			'return "$_src_exit"'|'return $_src_exit')
				_trap_suppress_source_return=0
				_trap_err_handled=1
				exit "$_tp_err_code"
				;;
		esac
	fi
	_trap_suppress_source_return=0

	if [ "$_trap_err_handled" -gt 0 ]; then
		unset _tp_err_code _tp_err_lineno
		return
	fi
	_trap_err_handled=1

	if [ -n "${_throw_error_message:-}" ] && [ ! -f "${_TRAP_ERROR_FILE}.msg" ]; then
		printf '%s' "$_throw_error_message" > "${_TRAP_ERROR_FILE}.msg"
	fi
	_throw_error_message=""

	_trap_push_caller_frames "$_tp_err_code" "$_tp_err_lineno"

	if _trap_is_root_process; then
		_print_call_stack "$_tp_err_code"
		: > "$_TRAP_ERROR_FILE"
		rm -f "${_TRAP_ERROR_FILE}.msg"
	fi

	exit "$_tp_err_code"
}

if [ "${BASH_VERSINFO[0]:-0}" -ge 4 ]; then
	# Override exit so intentional `exit N` is distinguishable from set -u failures.
	exit() {
		_trap_exit_intentional=1
		builtin exit "$@"
	}

	_trap_exit() {
		_tp_exit_code="$1"
		_tp_exit_lineno="$2"

		if [ "$_tp_exit_code" != 0 ] && [ "$_trap_err_handled" = 0 ] && [ "$_trap_exit_intentional" = 0 ]; then
			_trap_err "$_tp_exit_code" "$_tp_exit_lineno"
		fi

		if _function_exists '_onexit'; then
			_onexit "$_tp_exit_code" "$_tp_exit_lineno" "$0"
		fi

		unset _tp_exit_code _tp_exit_lineno
	}

	trap '_trap_exit $? $LINENO' EXIT
fi

trap '_trap_err $? $LINENO' ERR
