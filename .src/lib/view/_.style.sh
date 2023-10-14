# Check the post by @jafrog to understand this better: http://jafrog.com/2013/11/23/colors-in-terminal.html

ESC=$(printf '\033')

_bold="1"
_italic="3"
_underline="4"
_inverted="7"

_text_black="30"
_text_red="31"
_text_green="32"
_text_yellow="33"
_text_blue="34"
_text_magenta="35"
_text_cyan="36"
_text_white="37"
_text_grey="38;5;242"

_bg_black="40"
_bg_red="41"
_bg_green="42"
_bg_yellow="43"
_bg_blue="44"
_bg_purple="45"
_bg_cyan="46"
_bg_white="47"

_style_reset="${ESC}[0m"

function _.style {
    local _text="$1"
    shift

    local _style_numbers
    _style_numbers="$(
        printf "%d\n" "${@}" | while IFS= read -r _style_number; do
            printf "%b" "$_style_number;"
        done
    )"

    _styles="${ESC}[${_style_numbers%%;}m"

    printf "%b%s%b" "$_styles" "$_text" "$_style_reset"
}
