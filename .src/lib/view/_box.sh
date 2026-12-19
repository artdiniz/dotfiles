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

# Parse border syntax for each side. POSIX indirect expansion via eval.
_border_value=""
_left_border_descriptor_length=0
for _border_var_name in _top_border_descriptor _right_border_descriptor _bottom_border_descriptor _left_border_descriptor; do
    eval "_border_value=\${$_border_var_name}"
    _parse_border_description_syntax "$_border_value" "$_border_var_name" "${_border_var_name}_length"
done

# Get content dimensions: max line width and line count.
_content_colum_count=0
_content_lines_count=0
while IFS= read -r _content_line; do
    _current_line_column_count="${#_content_line}"
    [ "$_content_colum_count" -lt "$_current_line_column_count" ] && _content_colum_count="$_current_line_column_count"
    _content_lines_count=$(( _content_lines_count + 1 ))
done <<EOF
$_content
EOF

# POSIX char-at: sets _box_char_result to char at position $1 in $2
_box_char_at() {
    _bca_pos="$1"
    _bca_str="$2"
    _bca_i=0
    while [ "$_bca_i" -lt "$_bca_pos" ]; do
        _bca_str="${_bca_str#?}"
        _bca_i=$(( _bca_i + 1 ))
    done
    _bca_rest="${_bca_str#?}"
    _box_char_result="${_bca_str%"$_bca_rest"}"
}

# Renders one box line; sets variable named in $3 (avoids $() fork per call).
_render_box_line() {
    _rbl_line_content="$1"
    _rbl_line_number="$2"
    _rbl_result_var="$3"

    _rbl_left_border=""
    _rbl_printed_left="$(printf '%b' "$_left_border_descriptor")"
    while IFS= read -r _rbl_left_border_string; do
        _rbl_len=${#_rbl_left_border_string}
        [ "$_rbl_len" -eq 0 ] && continue
        _rbl_pos=$(( _rbl_line_number % _rbl_len ))
        _box_char_at "$_rbl_pos" "$_rbl_left_border_string"
        _rbl_left_border="$_rbl_left_border$_box_char_result"
    done <<EOF
$_rbl_printed_left
EOF

    _rbl_right_border=""
    _rbl_printed_right="$(printf '%b' "$_right_border_descriptor")"
    while IFS= read -r _rbl_right_border_string; do
        _rbl_len=${#_rbl_right_border_string}
        [ "$_rbl_len" -eq 0 ] && continue
        _rbl_pos=$(( _rbl_line_number % _rbl_len ))
        _box_char_at "$_rbl_pos" "$_rbl_right_border_string"
        _rbl_right_border="$_rbl_right_border$_box_char_result"
    done <<EOF
$_rbl_printed_right
EOF

    _rbl_padding_right="$(_repeat_string "$_padding_right_size")"
    _rbl_padding_left="$(_repeat_string "$_padding_left_size")"
    _rbl_padding_end_size=$(( _content_colum_count - ${#_rbl_line_content} ))
    _rbl_padding_end="$(_repeat_string "$_rbl_padding_end_size")"

    _rbl_value="$_rbl_left_border$_rbl_padding_left$_rbl_line_content$_rbl_padding_end$_rbl_padding_right$_rbl_right_border"
    eval "$_rbl_result_var=\$_rbl_value"
}

# Render content lines
_box_content=""
_rbl_out=""
_current_box_line_number=$_padding_top_size
while IFS= read -r _content_line; do
    _render_box_line "$_content_line" "$_current_box_line_number" _rbl_out
    _box_content="$_box_content$_rbl_out$_invisible_char\\n"
    _current_box_line_number=$(( _current_box_line_number + 1 ))
done <<EOF
$_content
EOF

_horizontal_borders_width=$(( _padding_left_size + _content_colum_count + _padding_right_size ))
_horizontal_borders_margin_left="$(_repeat_string "$_left_border_descriptor_length")"

# Top border
_box_top_border=""
_printed_top="$(printf %b "$_top_border_descriptor")"
while IFS= read -r _top_border_string; do
    _box_top_border_string="$(_repeat_string "$_horizontal_borders_width" "$_top_border_string")"
    _box_top_border="$_box_top_border$_horizontal_borders_margin_left$_box_top_border_string$_invisible_char\\n"
done <<EOF
$_printed_top
EOF

# Bottom border
_box_bottom_border=""
_printed_bottom="$(printf %b "$_bottom_border_descriptor")"
while IFS= read -r _bottom_border_string; do
    _box_bottom_border_string="$(_repeat_string "$_horizontal_borders_width" "$_bottom_border_string")"
    _box_bottom_border="$_box_bottom_border$_horizontal_borders_margin_left$_box_bottom_border_string$_invisible_char\\n"
done <<EOF
$_printed_bottom
EOF

# Padding lines
_box_padding_top=""
_box_padding_bottom=""
_vertical_padding_filler="$(_repeat_string "$_content_colum_count")"
_vertical_padding_height=$(( _padding_top_size + _padding_bottom_size ))
i=0
while [ "$i" -lt "$_vertical_padding_height" ]; do
    if [ "$i" -lt "$_padding_top_size" ]; then
        _render_box_line "$_vertical_padding_filler" "$i" _rbl_out
        _box_padding_top="$_box_padding_top$_rbl_out$_invisible_char\\n"
    else
        _render_box_line "$_vertical_padding_filler" "$(( _content_lines_count + i ))" _rbl_out
        _box_padding_bottom="$_box_padding_bottom$_rbl_out$_invisible_char\\n"
    fi
    i=$(( i + 1 ))
done

printf "%b" "$_box_top_border"
printf "%b" "$_box_padding_top"
printf "%b" "$_box_content"
printf "%b" "$_box_padding_bottom"
printf "%b" "$_box_bottom_border"
