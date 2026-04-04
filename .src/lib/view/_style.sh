#!/usr/bin/env dotfiles

# Check the post by @jafrog to understand this better: http://jafrog.com/2013/11/23/colors-in-terminal.html

ESC="$(printf '\033')"

#START style numbers by name
_fg_bold="1"
_fg_italic="3"
_fg_underline="4"
_fg_inverted="7"

_fg_black="30"
_fg_red="31"
_fg_green="32"
_fg_yellow="33"
_fg_blue="34"
_fg_purple="35"
_fg_cyan="36"
_fg_white="37"
_fg_grey="38;5;242"

_bg_black="40"
_bg_red="41"
_bg_green="42"
_bg_yellow="43"
_bg_blue="44"
_bg_purple="45"
_bg_cyan="46"
_bg_white="47"

_style_reset="\e[0m"
#END style numbers by name

_text="$1"
_styles=""
shift
while [ "$#" -gt 0 ]; do
    _style_name="$1"
    _style_number_var_name="_$_style_name"
    _style_number=""
    # POSIX-safe indirect expansion using eval
    eval "_style_number=\"\${${_style_number_var_name}-}\""
    _styles="$_styles$_style_number;"
    shift
done

_styles="${ESC}[${_styles%%;}m"

printf "%b%s%b" "$_styles" "$_text" "$_style_reset"
