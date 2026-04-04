#!/usr/bin/env dotfiles

_prompt_string="$1"
_default_value="$2"
_prompt_string_with_default_value="$_prompt_string [y/n]"

case "$_default_value" in
    y|Y)
        _prompt_string_with_default_value="$_prompt_string [Y/n]"
    ;;
    n|N)
        _prompt_string_with_default_value="$_prompt_string [y/N]"
    ;;
esac

printf '%s ' "$_prompt_string_with_default_value"
read -r _answer < /dev/tty

[ -z "$_answer" ] && _answer="$_default_value"

_clear_n_lines_above 0

case "$_answer" in
    y|Y)
        printf "\n"
        exit 0
    ;;
    n|N)
        printf "\n"
        exit 1
    ;;
    *)
        exec "$0" "$_prompt_string" "$_default_value"
    ;;
esac