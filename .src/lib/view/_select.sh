#!/usr/bin/env dotfiles
IFS_OLD="$IFS"
_nl='
'
IFS="$_nl"

_select_prompt="$1"

_use_labels=0
if [ "$2" = "--with-labels" ]; then
	_use_labels=1
	shift
fi

_options="$2"
_selected_options="${3:-}"

_options_with_labels="$(
	# shellcheck disable=SC2086
	set -- ${_options}
	while [ "$#" -gt 0 ]; do
		_option_value="$1"
		shift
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
			_option_label="$(_style "$_option_raw_label" fg_inverted) $(_style "selected" fg_purple fg_italic)"
		else
			_option_label="$_option_raw_label"
		fi

		printf "%s\n" "$_option_value" "$_option_label"
	done
)"

_selection=""
_stop=1

# shellcheck disable=SC2086
_select_alternative "$_select_prompt" _selection $_options_with_labels "CONTINUE" "$(_style "CONTINUE" fg_bold fg_italic)"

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
	if [ -n "$_selected_options" ]; then
		printf '%s\n' "$_selected_options"
	fi
	exit 0
elif [ -n "$_old_selected_options" ] && [ -n "$_new_selected_options" ]; then
	_selected_options="$_old_selected_options$_nl$_new_selected_options"
elif [ -n "$_old_selected_options" ]; then
	_selected_options="$_old_selected_options"
elif [ -n "$_new_selected_options" ]; then
	_selected_options="$_new_selected_options"
else
	_selected_options=""
fi

if [ "$_use_labels" -eq 1 ]; then
	_select "$_select_prompt" --with-labels "$_options" "$_selected_options"
else
	_select "$_select_prompt" "$_options" "$_selected_options"
fi

IFS="$IFS_OLD"
