#!/usr/bin/env dotfiles
_raw_render_string=""
while IFS= read -r _stdin; do
	_raw_render_string="${_raw_render_string}${_stdin}\\n"
done

_render_string="$_raw_render_string"
_clear_n_lines_above "$(_count_render_lines "${_last_render:-}")"
_last_render="$_render_string"
printf '%b\n' "$_render_string"
