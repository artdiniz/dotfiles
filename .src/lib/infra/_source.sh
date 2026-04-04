_source() {
    _source_file="$1"
    _source_name="$(basename "$_source_file" .sh)"
    eval "$_source_name() {
        if command -v caller >/dev/null 2>&1; then
            _caller_info=\$(caller 0 | awk '{print \$3 \":\" \$1}')
        else
            _caller_info=\"\${_DOTFILES_SCRIPT:-\$0}\"
        fi
        _TRAP_ERROR_FILE=\"\$_TRAP_ERROR_FILE\" \
        _TRAP_PARENT_STACK=\"\${_TRAP_PARENT_STACK:-}\${_TRAP_PARENT_STACK:+
}|\$_trap_stack_position| \$_caller_info\" \
        \"$_source_file\" \"\$@\"
    }"
}
