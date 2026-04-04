_.source() {
    _source_file="$1"
    _source_name="$(basename "$_source_file" .sh)"
    eval "$_source_name() {
        _caller_info=\$(caller 0 | awk '{print \$3 \":\" \$1}')
        _trap_stack_position=\$((_trap_stack_position - 1)) \\
        _TRAP_PARENT_STACK=\"\${_TRAP_PARENT_STACK:-}\${_TRAP_PARENT_STACK:+\$'\\n'}|\$_trap_stack_position| \$_caller_info\" \\
        bash -c '
            . \"\$1\"; shift
            _onerror() {
                _err_msg=\"\$1\"; _err_code=\$2; _err_line=\$3; _err_script=\"\$4\"
                _stack=\"error stack |\$_trap_stack_position| exit code \$_err_code at \$_err_script:\$_err_line\"
                if [ -n \"\${_TRAP_PARENT_STACK:-}\" ]; then
                    _stack=\"\$_stack
\$(echo \"\$_TRAP_PARENT_STACK\" | while IFS= read -r _entry; do echo \"error stack \$_entry\"; done)\"
                fi
                _stack=\"\$_stack
error stack |@| exit code \$_err_code\"
                _.log printf \"%s\\n\" \"\$_err_msg\" \"\$_stack\"
                exit \"\$_err_code\"
            }
            . \"\$0\" \"\$@\"
        ' \"$_source_file\" \"\$BASH_ENV\" \"\$@\"
    }"
}
