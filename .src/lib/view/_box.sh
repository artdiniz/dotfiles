#!/usr/bin/env dotfiles
. "$_DOTFILES_DIR"/.src/lib/view/__engine/_parse_border_description_syntax.sh
. "$_DOTFILES_DIR"/.src/lib/view/__engine/_repeat_string.sh
. "$_DOTFILES_DIR"/.src/lib/view/__engine/_clock_wise_set_values.sh

_content=""
_border_descriptors=""
_padding_sizes=""
_invisible_char=' '

if [ "$#" -eq 1 ]; then
    _content="$1"
elif [ "$#" -eq 2 ]; then
    _content="$2"
    _border_descriptors="$1"
elif [ "$#" -eq 3 ]; then
    _content="$3"
    _border_descriptors="$1"
    _padding_sizes="$2"
fi

_padding_top_size=0
_padding_right_size=0
_padding_bottom_size=0
_padding_left_size=0

_clock_wise_set_values "$_padding_sizes" _padding_top_size _padding_right_size _padding_bottom_size _padding_left_size


_top_border_descriptor='2(_)(-)'
_right_border_descriptor='2(|)(|)'
_bottom_border_descriptor='2(–)(¯)'
_left_border_descriptor='2(|)(|)'

_clock_wise_set_values "$_border_descriptors" _top_border_descriptor _right_border_descriptor _bottom_border_descriptor _left_border_descriptor

while IFS= read -r _border_var_name; do
    _parse_border_description_syntax "${!_border_var_name}" $_border_var_name $_border_var_name'_length'
done <<<"$(printf %s'\n' _top_border_descriptor _right_border_descriptor _bottom_border_descriptor _left_border_descriptor)"

# Get content dimensions
_content_colum_count=0
_content_lines_count=0
while IFS= read -r _content_line; do
    _current_line_column_count="${#_content_line}"
    [ $_content_colum_count -lt $_current_line_column_count ] && _content_colum_count="$_current_line_column_count";
    _content_lines_count=$(( _content_lines_count + 1 ))
done <<<"$_content"

_render_box_line() {
    _line_content="$1"
    _line_number="$2"

    _box_line_left_border=""
    while IFS= read -r _left_border_string ; do
        _current_left_box_char_position=$(( ($_line_number % ${#_left_border_string}) ))
        _current_left_box_char="${_left_border_string:$_current_left_box_char_position:1}"
        _box_line_left_border+="$_current_left_box_char"
    done <<<"$(printf '%b' "$_left_border_descriptor")"

    _box_line_right_border=""
    while IFS= read -r _right_border_string ; do
        _current_right_box_char_position=$(( ($_line_number % ${#_right_border_string}) ))
        _current_right_box_char="${_right_border_string:$_current_right_box_char_position:1}"
        _box_line_right_border+="$_current_right_box_char"
    done <<<"$(printf '%b' "$_right_border_descriptor")"

    _padding_right="$(_repeat_string "$_padding_right_size")"
    _padding_left="$(_repeat_string "$_padding_left_size")"

    _padding_end_size=$(( _content_colum_count - ${#_line_content} ))
    _padding_end="$(_repeat_string "$_padding_end_size")"

    printf %b%s%b%s%s%b "$_box_line_left_border" "$_padding_left" "$_line_content" "$_padding_end" "$_padding_right" "$_box_line_right_border"
}

_box_content=""
_current_box_line_number=$_padding_top_size
while IFS=  read -r _content_line; do
    _box_content+="$(_render_box_line "$_content_line" "$_current_box_line_number")"$_invisible_char'\n'
    _current_box_line_number=$(( _current_box_line_number + 1 ))
done <<<"$_content"

_horizontal_borders_width=$(( _padding_left_size + _content_colum_count + _padding_right_size ))
_horizontal_borders_margin_left="$(_repeat_string "$_left_border_descriptor_length")"

_box_top_border=""
while IFS= read -r _top_border_string ; do
    _box_top_border_string="$(_repeat_string "$_horizontal_borders_width" "$_top_border_string")"
    _box_top_border+="$_horizontal_borders_margin_left$_box_top_border_string""$_invisible_char"'\n'
done <<<"$(printf %b "$_top_border_descriptor")"

_box_bottom_border=""
while IFS= read -r _bottom_border_string ; do
    _box_bottom_border_string="$(_repeat_string "$_horizontal_borders_width" "$_bottom_border_string")"
    _box_bottom_border+="$_horizontal_borders_margin_left""$_box_bottom_border_string""$_invisible_char"'\n'
done <<<"$(printf %b "$_bottom_border_descriptor")"

_box_padding_top=""
_box_padding_bottom=""

_vertical_padding_filler="$(_repeat_string "$_content_colum_count")"
_vertical_padding_height=$(( $_padding_top_size + $_padding_bottom_size ))
i=0; while [ $i -lt "$_vertical_padding_height" ]; do
    if [ $i -lt $_padding_top_size ]; then
        _box_padding_top_string="$(_render_box_line "$_vertical_padding_filler" "$i")"
        _box_padding_top+="$_box_padding_top_string$_invisible_char"'\n'
    else
        _box_padding_bottom_string="$(_render_box_line "$_vertical_padding_filler" "$(( $_content_lines_count + $i ))")"
        _box_padding_bottom+="$_box_padding_bottom_string$_invisible_char"'\n'
    fi
    i=$(( i + 1 ))
done

printf "%b" "$_box_top_border"
printf "%b" "$_box_padding_top"
printf "%b" "$_box_content"
printf "%b" "$_box_padding_bottom"
printf "%b" "$_box_bottom_border"
