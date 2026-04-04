#!/usr/bin/env dotfiles
_render_string="$1"
read -r _count <<< "$(printf "${_render_string#\\n}\n" | wc -l)"
echo $_count
