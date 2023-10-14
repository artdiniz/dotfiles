
_select_alternative() {
  # Usage: _select_alternative _selected_variable_name [--with-labels] "value1" ["label1"] "value2" ["label2"] ...
  # Replicates the behavior of 'select' without using the 'select' statement.
  # The chosen option's VALUE will be assigned to the variable named by the first argument.
  #
  # --with-labels (optional): If present, every odd argument after this flag is treated as
  #                           the label for the preceding even argument (which is the value).
  #                           Example: _select_alternative my_choice --with-labels "app" "Application" "db" "Database"
  #                           If --with-labels is NOT present, all arguments are treated as values.
  #                           Example: _select_alternative my_choice "Apple" "Banana" "Cherry"
  #
  # NOTE: This version avoids arrays for strict POSIX compliance.
  #       Options containing spaces must be quoted when passed to the function.

  local _select_prompt="$1"
  shift

  local _result_var="$1"
  shift

  local _option_values_str=""
  local _option_labels_str=""
  local _num_options=0

  # Build space-separated strings of values and labels
	while [ "$#" -gt 0 ]; do
		local _current_value="$1"
		shift
		local _current_label
		if [ "$#" -gt 0 ]; then
			_current_label="$1"
			shift
		else
			# If no label provided for a value, use the value itself as the label
			_current_label="$_current_value"
		fi

		# Quoting each value/label is essential to handle spaces correctly when parsing later
		_option_values_str="$_option_values_str${_option_values_str:+$'\n'}$_current_value"
		_option_labels_str="$_option_labels_str${_option_labels_str:+$'\n'}$_current_label"
		_num_options=$((_num_options + 1))
	done

	if [ "$_num_options" -eq 0 ]; then
		_.throw 127 "Error: No options provided for _select_alternative."
	fi

  	_.log printf "%s\n" "==== "
	_.log printf "%s\n" "$_select_prompt"
	_.log printf "%s\n" "==== "

	local _current_option_idx=0
	local _temp_values_str="$_option_values_str"
	local _temp_labels_str="$_option_labels_str"

	set -- $_temp_labels_str # Temporarily set positional parameters from the labels string

	while [ "$#" -gt 0 ]; do
	  _current_option_idx=$((_current_option_idx + 1))
	  local _display_label="$1"
	  _.log printf "%s) %s\n" "$_current_option_idx" "$_display_label"
	  shift # Move to the next label
	done

	# Read user input
	local _input
	read -r _input


	_select_clear() {
		_next_call_add_line_count=${_next_call_add_line_count:-0}
		_select_rendered_line_count_default=$(( _next_call_add_line_count + 2 + $(_count_render_lines "$_select_prompt") + $(_count_render_lines "$_option_labels_str") ))
		_select_rendered_line_count="${_select_rendered_line_count:-}"
		if [ -z "$_select_rendered_line_count" ]; then
			_select_rendered_line_count="$_select_rendered_line_count_default"
		fi

		_.log _clear_n_lines_above $(( _select_rendered_line_count ))
		_select_rendered_line_count=""
		_next_call_add_line_count=${1:-0}
	}

	_select_error_message=""
	_onerror() {
		# shellcheck disable=SC2317
		_select_error_message="$1"
		# shellcheck disable=SC2317
		_select_error_code="$2"

		# shellcheck disable=SC2317
		if [ "$_select_error_code" -ne 127 ]; then
			unset -f _onerror
			_.throw "$_select_error_code"
		fi
	}

	# Validate input
	if ! printf "%d" "$_input" &>/dev/null; then
	  _.throw 127 "Invalid input. Please enter a number."
	fi

	if [ "$_input" -ge 1 ] && [ "$_input" -le "$_num_options" ]; then
	  # Valid selection, now find the corresponding value
	  local _selected_value=""
	  _current_option_idx=0
	  set -- $_option_values_str # Temporarily set positional parameters from the values string

	  while [ "$#" -gt 0 ]; do
		_current_option_idx=$((_current_option_idx + 1))
		if [ "$_current_option_idx" -eq "$_input" ]; then
		  # Remove surrounding quotes from the actual value before assigning
		  _selected_value="$1"
		  break
		fi
		shift # Move to the next value
	  done

	  eval "$_result_var=\"$_selected_value\""
	else
	  _.throw 127 "Invalid selection. Please enter a number between 1 and $_num_options."
	fi

	if [ -n "$_select_error_message" ]; then
		_select_clear $(( $(_count_render_lines "$_select_error_message") ))
		_.log printf "%s\n" "$_select_error_message"
		_select_error_message=""
	else
		_select_clear
	fi
}

function _.select {
	IFS_OLD="$IFS"
	IFS=$'\n'
	
	local _select_prompt="$1"

	local _use_labels=0
	if [ "$2" = "--with-labels" ]; then
		_use_labels=1
		shift
	fi

	local _options="$2"
	local _selected_options="${3:-}"

	_options_with_labels="$(
		set -- ${_options}
		while [ "$#" -gt 0 ]; do
			local _option_value="$1"
			shift
			local _option_raw_label
			if [ "$_use_labels" -eq 1 ] && [ "$#" -gt 0 ]; then
				_option_raw_label="$1"
				shift
			else
				# If no label provided for a value, use the value itself as the label
				_option_raw_label="$_option_value"
			fi

			_selected_option="$(
				comm -12 /dev/fd/3 /dev/fd/4 3<<-FILE1 4<<-FILE2
					$(
						sort <<-SORT
							$_option_value
						SORT
					)
				FILE1
					$(
						sort <<-SORT
							$_selected_options
						SORT
					)
				FILE2
			)"

			if [ "$_selected_option" = "$_option_value" ]; then
				_option_label="$(_.style "$_option_raw_label" "$_inverted") $(_.style "selected" "$_text_magenta" "$_italic")"
			else
				_option_label="$_option_raw_label"
			fi
			
			printf "%s\n" "$_option_value" "$_option_label"
		done
	)"

	local _selection=""
	local _stop=1

	_select_alternative "$_select_prompt" _selection $_options_with_labels "CONTINUE" "$(_.style "CONTINUE" "$_bold" "$_italic")"
	
	if [ "$_selection" = "CONTINUE" ]; then
		_stop=0
	fi

	_old_selected_options="$(
		comm -23 /dev/fd/3 /dev/fd/4 3<<-FILE1 4<<-FILE2
			$(
				sort <<-SORT
					$_selected_options
				SORT
			)
		FILE1
			$(
				sort <<-SORT
					$_selection
				SORT
			)
		FILE2
	)"

	_new_selected_options="$(
		comm -23 /dev/fd/3 /dev/fd/4 3<<-FILE1 4<<-FILE2
			$(
				sort <<-SORT
					$_selection
				SORT
			)
		FILE1
			$(
				sort <<-SORT
					$_selected_options
				SORT
			)
		FILE2
	)"

	if [ $_stop -eq 0 ]; then
		printf '%b' "$_selected_options"
		return 0
	elif [ -n "$_old_selected_options" ] && [ -n "$_new_selected_options" ]; then
		_selected_options="$_old_selected_options"$'\n'"$_new_selected_options"
	elif [ -n "$_old_selected_options" ]; then
		_selected_options="$_old_selected_options"
	elif [ -n "$_new_selected_options" ]; then
		_selected_options="$_new_selected_options"
	else
		_selected_options=""
	fi

	if [ "$_use_labels" -eq 1 ]; then
		_.select "$_select_prompt" --with-labels "$_options" "$_selected_options"
	else
		_.select "$_select_prompt" "$_options" "$_selected_options"
	fi
	
	IFS="$IFS_OLD"
}
