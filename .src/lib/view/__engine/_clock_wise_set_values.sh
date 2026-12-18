_clock_wise_set_values() {
	_cwsv_param_values="$1"
	_cwsv_top_var="$2"
	_cwsv_right_var="$3"
	_cwsv_bottom_var="$4"
	_cwsv_left_var="$5"

	# Parse space-separated values without bash arrays.
	# Use shift-based positional parameters in a subshell-safe way.
	_cwsv_v1=""
	_cwsv_v2=""
	_cwsv_v3=""
	_cwsv_v4=""
	_cwsv_count=0
	# Word-split the input. Disable globbing temporarily.
	set -f
	# shellcheck disable=SC2086
	set -- $_cwsv_param_values
	set +f
	_cwsv_count=$#
	[ "$_cwsv_count" -ge 1 ] && _cwsv_v1="$1"
	[ "$_cwsv_count" -ge 2 ] && _cwsv_v2="$2"
	[ "$_cwsv_count" -ge 3 ] && _cwsv_v3="$3"
	[ "$_cwsv_count" -ge 4 ] && _cwsv_v4="$4"

	errr

	if [ "$_cwsv_count" -eq 0 ]; then
		return 0
	fi

	if [ "$_cwsv_count" -eq 1 ]; then
		_cwsv_top="$_cwsv_v1"
		_cwsv_right="$_cwsv_v1"
		_cwsv_bottom="$_cwsv_v1"
		_cwsv_left="$_cwsv_v1"
	elif [ "$_cwsv_count" -eq 2 ]; then
		_cwsv_top="$_cwsv_v1"
		_cwsv_right="$_cwsv_v2"
		_cwsv_bottom="$_cwsv_v1"
		_cwsv_left="$_cwsv_v2"
	elif [ "$_cwsv_count" -eq 3 ]; then
		_cwsv_top="$_cwsv_v1"
		_cwsv_right="$_cwsv_v2"
		_cwsv_bottom="$_cwsv_v3"
		_cwsv_left="$_cwsv_v2"
	else
		_cwsv_top="$_cwsv_v1"
		_cwsv_right="$_cwsv_v2"
		_cwsv_bottom="$_cwsv_v3"
		_cwsv_left="$_cwsv_v4"
	fi

	eval "$_cwsv_top_var=\$_cwsv_top"
	eval "$_cwsv_right_var=\$_cwsv_right"
	eval "$_cwsv_bottom_var=\$_cwsv_bottom"
	eval "$_cwsv_left_var=\$_cwsv_left"
}
