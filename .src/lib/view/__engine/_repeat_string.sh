_repeat_string() {
	_rs_size="$1"
	_rs_str="${2:- }"

	# Build repeated string until it reaches at least the requested size
	_rs_result=""
	while [ "${#_rs_result}" -lt "$_rs_size" ]; do
		_rs_result="$_rs_result$_rs_str"
	done

	# Truncate to exact size by removing trailing chars (POSIX, no external tools)
	while [ "${#_rs_result}" -gt "$_rs_size" ]; do
		_rs_result="${_rs_result%?}"
	done

	# If the source string contained backslashes, escape them in the output so
	# downstream printf "%b" doesn't interpret them as escape sequences.
	case "$_rs_str" in
		*\\*)
			_rs_escaped=""
			_rs_remaining="$_rs_result"
			while [ -n "$_rs_remaining" ]; do
				_rs_first="${_rs_remaining%"${_rs_remaining#?}"}"
				case "$_rs_first" in
					\\) _rs_escaped="$_rs_escaped\\\\" ;;
					*)  _rs_escaped="$_rs_escaped$_rs_first" ;;
				esac
				_rs_remaining="${_rs_remaining#?}"
			done
			printf '%s' "$_rs_escaped"
			;;
		*)
			printf '%s' "$_rs_result"
			;;
	esac
}
