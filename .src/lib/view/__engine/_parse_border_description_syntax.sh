_parse_border_description_syntax() {
	_pbds_raw_border="$1"
	_pbds_border_var_name="$2"
	_pbds_border_length_var_name="${3:-}"

	# Substitute special-char aliases: \s → space, \t → tab.
	# POSIX loop replacement (no bash ${//} or sed fork).
	_pbds_replace_alias() {
		# $1 = alias char (e.g. 's'), $2 = replacement char
		_pra_alias="$1"
		_pra_repl="$2"
		_pra_out=""
		_pra_in="$_pbds_raw_border"
		while [ -n "$_pra_in" ]; do
			# Match "\$_pra_alias" prefix
			case "$_pra_in" in
				"\\$_pra_alias"*)
					_pra_out="$_pra_out$_pra_repl"
					_pra_in="${_pra_in#?}"
					_pra_in="${_pra_in#?}"
					;;
				*)
					_pra_first="${_pra_in%"${_pra_in#?}"}"
					_pra_out="$_pra_out$_pra_first"
					_pra_in="${_pra_in#?}"
					;;
			esac
		done
		_pbds_raw_border="$_pra_out"
	}

	_pbds_replace_alias 's' ' '
	_pbds_replace_alias 't' "$(printf '\t')"

	# Extract first/second/last char POSIX-style
	_pbds_first_char="${_pbds_raw_border%"${_pbds_raw_border#?}"}"
	_pbds_rest="${_pbds_raw_border#?}"
	_pbds_second_char="${_pbds_rest%"${_pbds_rest#?}"}"
	_pbds_last_char=""
	if [ -n "$_pbds_raw_border" ]; then
		_pbds_tmp="$_pbds_raw_border"
		while [ -n "${_pbds_tmp#?}" ]; do
			_pbds_tmp="${_pbds_tmp#?}"
		done
		_pbds_last_char="$_pbds_tmp"
	fi

	# Detect "N(border1)(border2)...(borderN)" syntax
	if [ "$_pbds_first_char" -eq "$_pbds_first_char" ] 2>/dev/null \
		&& [ "$_pbds_second_char" = "(" ] \
		&& [ "$_pbds_last_char" = ")" ]; then

		_pbds_qt_borders=$_pbds_first_char
		_pbds_borders_description="${_pbds_raw_border#?}"
		_pbds_qt_parsed_borders=0
		_pbds_parsed_borders=""

		_pbds_STATE_NOT_READING=1
		_pbds_STATE_START_READING=2
		_pbds_STATE_READING=3
		_pbds_STATE_READING_ESCAPE_NEXT=4
		_pbds_STATE_END_READING=5

		_pbds_state=$_pbds_STATE_NOT_READING
		_pbds_current_border=""
		_pbds_in="$_pbds_borders_description"

		while [ "$_pbds_qt_parsed_borders" -lt "$_pbds_qt_borders" ] && [ -n "$_pbds_in" ]; do
			_pbds_char="${_pbds_in%"${_pbds_in#?}"}"
			_pbds_in="${_pbds_in#?}"

			# Compute next state
			_pbds_next_state=$_pbds_state
			case "$_pbds_state" in
				"$_pbds_STATE_NOT_READING"|"$_pbds_STATE_END_READING")
					[ "$_pbds_char" = "(" ] && _pbds_next_state=$_pbds_STATE_START_READING
					;;
				"$_pbds_STATE_READING_ESCAPE_NEXT")
					_pbds_next_state=$_pbds_STATE_READING
					;;
				"$_pbds_STATE_START_READING"|"$_pbds_STATE_READING")
					if [ "$_pbds_char" = ")" ]; then
						_pbds_next_state=$_pbds_STATE_END_READING
					elif [ "$_pbds_char" = "\\" ]; then
						_pbds_next_state=$_pbds_STATE_READING_ESCAPE_NEXT
					else
						_pbds_next_state=$_pbds_STATE_READING
					fi
					;;
			esac
			_pbds_state=$_pbds_next_state

			# Apply state actions
			if [ "$_pbds_state" -eq "$_pbds_STATE_READING" ]; then
				if [ "$_pbds_char" = "\\" ]; then
					_pbds_current_border="$_pbds_current_border\\\\"
				else
					_pbds_current_border="$_pbds_current_border$_pbds_char"
				fi
			fi

			if [ "$_pbds_state" -eq "$_pbds_STATE_START_READING" ]; then
				_pbds_current_border=''
			fi

			if [ "$_pbds_state" -eq "$_pbds_STATE_END_READING" ]; then
				_pbds_parsed_borders="$_pbds_parsed_borders$_pbds_current_border\\n"
				_pbds_qt_parsed_borders=$(( _pbds_qt_parsed_borders + 1 ))
				_pbds_current_border=''
			fi
		done
	else
		_pbds_qt_borders=1
		_pbds_parsed_borders="$_pbds_raw_border"
	fi

	# Set caller's variables directly (this function is dot-sourced)
	eval "$_pbds_border_var_name=\$_pbds_parsed_borders"
	if [ -n "$_pbds_border_length_var_name" ]; then
		eval "$_pbds_border_length_var_name=\$_pbds_qt_borders"
	fi
}
