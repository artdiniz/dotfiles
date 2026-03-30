# Check the post by @jafrog to understand this better: http://jafrog.com/2013/11/23/colors-in-terminal.html

function _.style {
    local ESC="$(printf '\033')"
    
    #START style numbers by name
    local _fg_bold="1"
    local _fg_italic="3"
    local _fg_underline="4"
    local _fg_inverted="7"

    local _fg_black="30"
    local _fg_red="31"
    local _fg_green="32"
    local _fg_yellow="33"
    local _fg_blue="34"
    local _fg_purple="35"
    local _fg_cyan="36"
    local _fg_white="37"
    local _fg_grey="38;5;242"

    local _bg_black="40"
    local _bg_red="41"
    local _bg_green="42"
    local _bg_yellow="43"
    local _bg_blue="44"
    local _bg_purple="45"
    local _bg_cyan="46"
    local _bg_white="47"

    local _style_reset="\e[0m"
    #END style numbers by name
    
    local _text="$1"
    local _styles=""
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
}
