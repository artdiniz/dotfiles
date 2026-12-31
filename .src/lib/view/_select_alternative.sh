#!/usr/bin/env dotfiles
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

_select_prompt="$1"
shift

_result_var="$1"
shift

_option_values_str=""
_option_labels_str=""
_num_options=0
_nl='
'

# Build newline-separated strings of values and labels
while [ "$#" -gt 0 ]; do
	_current_value="$1"
	shift
	if [ "$#" -gt 0 ]; then
		_current_label="$1"
		shift
	else
		# If no label provided for a value, use the value itself as the label
		_current_label="$_current_value"
	fi

	_option_values_str="$_option_values_str${_option_values_str:+$_nl}$_current_value"
	_option_labels_str="$_option_labels_str${_option_labels_str:+$_nl}$_current_label"
	_num_options=$((_num_options + 1))
done

if [ "$_num_options" -eq 0 ]; then
	_throw 127 "Error: No options provided for _select_alternative."
fi

_log printf "%s\n" "==== "
_log printf "%s\n" "$_select_prompt"
_log printf "%s\n" "==== "

_current_option_idx=0
while IFS= read -r _display_label; do
  _current_option_idx=$((_current_option_idx + 1))
  _log printf "%s) %s\n" "$_current_option_idx" "$_display_label"
done <<EOF
$_option_labels_str
EOF

# Read user input
read -r _input < /dev/tty


_select_clear() {
	_next_call_add_line_count=${_next_call_add_line_count:-0}
	_select_rendered_line_count_default=$(( _next_call_add_line_count + 2 + $(_count_render_lines "$_select_prompt") + $(_count_render_lines "$_option_labels_str") ))
	_select_rendered_line_count="${_select_rendered_line_count:-}"
	if [ -z "$_select_rendered_line_count" ]; then
		_select_rendered_line_count="$_select_rendered_line_count_default"
	fi

	_log _clear_n_lines_above $(( _select_rendered_line_count ))
	_select_rendered_line_count=""
	_next_call_add_line_count=${1:-0}
}

# Validate input
if ! printf "%d" "$_input" >/dev/null 2>&1; then
  _throw 127 "Invalid input. Please enter a number."
fi

if [ "$_input" -ge 1 ] && [ "$_input" -le "$_num_options" ]; then
  # Valid selection, now find the corresponding value
  _selected_value=""
  _current_option_idx=0
  while IFS= read -r _candidate_value; do
	_current_option_idx=$((_current_option_idx + 1))
	if [ "$_current_option_idx" -eq "$_input" ]; then
	  _selected_value="$_candidate_value"
	  break
	fi
  done <<EOF
$_option_values_str
EOF

  _export "$_result_var" "$_selected_value"
else
  _throw 127 "Invalid selection. Please enter a number between 1 and $_num_options."
fi

_select_clear
