#!/usr/bin/env dotfiles
_render_string="$1"
_count="$(printf '%b\n' "${_render_string#\\n}" | wc -l)"
printf '%d\n' "$_count"
