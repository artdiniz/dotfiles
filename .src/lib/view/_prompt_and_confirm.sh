_prompt_and_confirm() {
    _pac_prompt_string="$1"
    _pac_result_var_name="$2"
    eval "_pac_default_value=\${$_pac_result_var_name}"

    if [ ${#_pac_default_value} -gt 0 ]; then
        _pac_prompt_string_with_default_value="$_pac_prompt_string ($_pac_default_value)"
    else
        _pac_prompt_string_with_default_value="$_pac_prompt_string"
    fi

    printf '%s ' "$_pac_prompt_string_with_default_value"
    read -r _pac_answer < /dev/tty

    if [ -z "$_pac_answer" ]; then
        _pac_answer="$_pac_default_value"
    fi

    _clear_n_lines_above 0

    if [ -n "$_pac_answer" ]; then
        _pac_styled_answer="$(_style "$_pac_answer" fg_underline)"
    else
        _pac_styled_answer="$(_style ' will be empty ' bg_black fg_white fg_bold)"
    fi

    printf '%s %s \n\n%s\n' \
        "$_pac_prompt_string" \
        "$_pac_styled_answer" \
        "$(_style "Confirm [y/N] and press Enter" fg_cyan)"

    read -r _pac_has_confirmed < /dev/tty

    if [ "$_pac_has_confirmed" = 'y' ]; then
        _clear_n_lines_above 2
        printf "\n"

        eval "$_pac_result_var_name=\$_pac_answer"
    else
        _clear_n_lines_above 3
        _prompt_and_confirm "$_pac_prompt_string" "$_pac_result_var_name"
    fi
}
