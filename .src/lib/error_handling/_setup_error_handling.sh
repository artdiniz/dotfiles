#!/usr/bin/env bash

if [ ${_DOTFILES_STRICT_MODE:-"1"} == '1' ]; then
	set -ueE -o pipefail
fi

if [ -z "${_trap_stack_position:-}" ]; then
	_trap_stack_position=0
fi
export _trap_stack_position=$((_trap_stack_position + 1))

function _.throw {
	local _code=${1:-1}
	local _message="${2:-""}"
	if [ -n "$_message" ]; then
		_throw_error_message="$(printf "\n$(_.style "[ERROR]" $_text_red $_bold) %s\n" "$_message")"
	fi
	return $_code
}

function _.trap_exit {
	_exit_code=$1
	_lineno=$2
	_script=$3
	_script_params=${@:4}

	if _.function_exists '_.onexit'; then
		_.onexit $_exit_code $_lineno $_script $_script_params
	fi
}

function _.trap_err {
	_exit_code=$1
	_lineno=$2
	_script=$3
	_script_params=${@:4}

	local _error_stack_message="error stack |$_trap_stack_position| exit code $_exit_code at $_script:$_lineno"$'\n'
	if [ $_trap_stack_position -eq 1 ]; then
		_error_stack_message+="error stack |@| exit code $_exit_code"$'\n'
	fi

	_throw_error_message_default="$(printf "\n%s\n" "$(_.style "[UNCAUGHT ERROR]" $_text_red $_bold)")"
	_throw_error_message=${_throw_error_message:-$_throw_error_message_default}

	if _.function_exists '_onerror'; then
		_onerror "$_throw_error_message" $_exit_code $_lineno $_script $_script_params
	else
		_.log printf "%s\n" "$_throw_error_message" "$_error_stack_message"
		exit "$_exit_code"
	fi
}

function _.trap_interruption {
	_exit_code=$1
	_lineno=$2
	_script=$3
	_script_params=${@:4}
	
	if [ $_trap_stack_position -eq 1 ]; then
		echo
		echo "INTERRUPTED" 
		echo "======"
	fi
	if _.function_exists '_.oninterrupt'; then
		_.oninterrupt $_exit_code $_lineno $_script $_script_params
	fi

	exit $_exit_code
}

trap '_.trap_err $? $LINENO $0 $@' ERR
trap '_.trap_interruption $? $LINENO $0 $@' SIGINT SIGHUP
trap '_.trap_exit $? $LINENO $0 $@' EXIT
