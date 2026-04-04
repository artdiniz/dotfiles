_throw() {
	local _code=${1:-1}
	local _message="${2:-""}"
	if [ -n "$_message" ]; then
		_throw_error_message="$(printf "\n$(_style "[ERROR]" fg_red fg_bold) %s\n" "$_message")"
	fi
	return $_code
}