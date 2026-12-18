_throw() {
	local _code=${1:-1}
	local _message="${2:-""}"
	if [ -n "$_message" ]; then
		_throw_error_message="$(printf "\n\033[31;1m[ERROR]\033[0m %s\n" "$_message")"
	fi
	return $_code
}