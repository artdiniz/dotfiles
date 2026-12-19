if [ "${_DOTFILES_IS_ROOT_PROCESS:-0}" = "1" ] || [ -z "${_DOTFILES_ROOT_PID:-}" ]; then
	unset _DOTFILES_IS_ROOT_PROCESS
	export _DOTFILES_ROOT_PID="$$"
fi

if [ -z "${_TRAP_ERROR_FILE:-}" ]; then
	_TRAP_ERROR_FILE="/tmp/_trap_err_$$_$(date +%s)"
	export _TRAP_ERROR_FILE
fi

_trap_err_handled=0
_trap_suppress_source_return=0
_trap_exit_intentional=0

_trap_is_root_process() {
	[ "$$" = "${_DOTFILES_ROOT_PID:-}" ] || return 1
	_tp_real_pid="$(sh -c 'ps -o ppid= -p "$PPID" 2>/dev/null' || printf '%s' "$$"; :)"
	_tp_real_pid="${_tp_real_pid#"${_tp_real_pid%%[! 	]*}"}"
	_tp_real_pid="${_tp_real_pid%"${_tp_real_pid##*[! 	]}"}"
	case "$_tp_real_pid" in
		"$_DOTFILES_ROOT_PID") unset _tp_real_pid; return 0 ;;
		*) unset _tp_real_pid; return 1 ;;
	esac
}

_trap_has_pid_frames() {
	_tp_hpf_pid="$1"
	if [ ! -s "$_TRAP_ERROR_FILE" ]; then
		unset _tp_hpf_pid
		return 1
	fi
	while IFS= read -r _tp_hpf_line || [ -n "$_tp_hpf_line" ]; do
		case "$_tp_hpf_line" in
			"${_tp_hpf_pid}|"*)
				unset _tp_hpf_pid _tp_hpf_line
				return 0
				;;
		esac
	done < "$_TRAP_ERROR_FILE"
	unset _tp_hpf_pid _tp_hpf_line
	return 1
}

_trap_push_caller_frames() {
	_tp_pcf_code="$1"
	_tp_pcf_fallback="${2:-0}"
	if _trap_has_pid_frames "$$"; then
		unset _tp_pcf_code _tp_pcf_fallback
		return 0
	fi
	printf '%s|exit code %s at %s:%s\n' "$$" "$_tp_pcf_code" "$0" "$_tp_pcf_fallback" >> "$_TRAP_ERROR_FILE"
	unset _tp_pcf_code _tp_pcf_fallback
}

# Single source of truth for formatting and printing the call stack.
# Reads raw entries from $_TRAP_ERROR_FILE (each line: "pid|info")
# and prefixes them with "error stack |position| info".
_print_call_stack() {
	_tp_ps_code="$1"
	_tp_ps_msg=""

	if [ -s "${_TRAP_ERROR_FILE}.msg" ]; then
		_tp_ps_msg="$(cat "${_TRAP_ERROR_FILE}.msg"; printf x)"
		_tp_ps_msg="${_tp_ps_msg%x}"
	elif [ -n "${_throw_error_message:-}" ]; then
		_tp_ps_msg="$_throw_error_message"
	fi

	if [ -n "$_tp_ps_msg" ]; then
		printf '\n\033[31;1m[ERROR]\033[0m %s\n' "$_tp_ps_msg" >&2
	else
		printf '\n\033[31;1m[UNCAUGHT ERROR]\033[0m\n' >&2
	fi

	_tp_ps_pos=0
	if [ -s "$_TRAP_ERROR_FILE" ]; then
		while IFS= read -r _tp_ps_line || [ -n "$_tp_ps_line" ]; do
			[ -n "$_tp_ps_line" ] && _tp_ps_pos=$((_tp_ps_pos + 1))
		done < "$_TRAP_ERROR_FILE"

		while IFS= read -r _tp_ps_line || [ -n "$_tp_ps_line" ]; do
			if [ -n "$_tp_ps_line" ]; then
				printf 'error stack |%s| %s\n' "$_tp_ps_pos" "${_tp_ps_line#*|}" >&2
				_tp_ps_pos=$((_tp_ps_pos - 1))
			fi
		done < "$_TRAP_ERROR_FILE"
	fi

	printf 'error stack |@| exit code %s\n' "$_tp_ps_code" >&2
	unset _tp_ps_code _tp_ps_msg _tp_ps_line _tp_ps_pos
}

_trap_interruption() {
	_tp_int_code="$1"
	_tp_int_lineno="$2"

	if _trap_is_root_process; then
		echo
		echo "INTERRUPTED"
		echo "======"
	fi

	if _function_exists '_oninterrupt'; then
		_oninterrupt "$_tp_int_code" "$_tp_int_lineno" "$0"
	fi

	_trap_err_handled=1
	_tp_int_exit="$_tp_int_code"
	unset _tp_int_code _tp_int_lineno
	exit "$_tp_int_exit"
}

trap '_trap_interruption $? $LINENO' INT HUP

if [ "${_DOTFILES_STRICT_MODE:-1}" = "1" ]; then
	if [ -n "${BASH_VERSION:-}" ]; then
		. "$_DOTFILES_DIR"/.src/lib/error_handling/_trap_bash.sh
	else
		_trap_sh_exit() {
			_tp_sh_code="$1"
			_tp_sh_lineno="${2:-0}"
			if [ "$_tp_sh_code" -ne 0 ] && [ "$_trap_err_handled" = 0 ]; then
				_trap_err_handled=1
				if [ -n "${_throw_error_message:-}" ] && [ ! -f "${_TRAP_ERROR_FILE}.msg" ]; then
					printf '%s' "$_throw_error_message" > "${_TRAP_ERROR_FILE}.msg"
				fi
				if [ -n "${_throw_error_message:-}" ] || [ -s "$_TRAP_ERROR_FILE" ]; then
					_throw_error_message=""
					_trap_push_caller_frames "$_tp_sh_code" "$_tp_sh_lineno"
				fi
				if _trap_is_root_process && [ -s "$_TRAP_ERROR_FILE" ]; then
					_print_call_stack "$_tp_sh_code"
					: > "$_TRAP_ERROR_FILE"
					rm -f "${_TRAP_ERROR_FILE}.msg"
				fi
			fi
			if _function_exists '_onexit'; then
				_onexit "$_tp_sh_code" "$_tp_sh_lineno" "$0"
			fi
			unset _tp_sh_code _tp_sh_lineno
		}
		trap '_trap_sh_exit $? $LINENO' EXIT
	fi
fi
