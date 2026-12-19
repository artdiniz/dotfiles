_throw() {
	if [ -n "${2:-}" ]; then
		_throw_error_message="$2"
	fi
	return "${1:-1}"
}
