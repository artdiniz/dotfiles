_source() {
    _source_file="$1"
    # Faster than $(basename ...) — avoids a subshell per env load
    _source_name="${_source_file##*/}"
    _source_name="${_source_name%.sh}"
    eval "$_source_name() {
        # Clear stale state so each independent error can print fresh
        rm -f \"\${_TRAP_ERROR_FILE}.printed\"

        if command -v caller >/dev/null 2>&1; then
            _caller_info=\$(caller 0 | awk '{print \$3 \":\" \$1}')
        else
            _caller_info=\"\${_DOTFILES_SCRIPT:-\$0}\"
        fi

        # Ensure error file exists so size checks don't fail before any error has occurred
        : >> \"\$_TRAP_ERROR_FILE\"

        # Record file size before child runs (for detecting real error vs intentional exit)
        _stack_lines_before=\$(wc -l < \"\$_TRAP_ERROR_FILE\")

        # Set up a path the child can write to (via _caller_eval) to forward
        # assignments back into our (the caller's) scope. We use a deterministic
        # path (no mktemp) and let _caller_eval create the file lazily on first use,
        # so functions that don't use _caller_eval incur no fork cost.
        _DOTFILES_EVAL_COUNTER=\$((\${_DOTFILES_EVAL_COUNTER:-0} + 1))
        _caller_eval_file=\"/tmp/_dotfiles_caller_eval_\$\$_\${_DOTFILES_EVAL_COUNTER}\"

        _DOTFILES_CALLER_EVAL_FILE=\"\$_caller_eval_file\" \\
        \"$_source_file\" \"\$@\" || {
            _src_exit=\$?
            _stack_lines_after_run=\$(wc -l < \"\$_TRAP_ERROR_FILE\")
            # If child pushed entries, it was a real error → push our caller info
            # AFTER child entries (so file is naturally deepest-first), then print.
            # Otherwise it was an intentional exit (e.g. _confirm answering 'no')
            if [ \"\$_stack_lines_after_run\" -gt \"\$_stack_lines_before\" ]; then
                printf '%s|exit code %s at %s\n' \"\$_trap_stack_position\" \"\$_src_exit\" \"\$_caller_info\" >> \"\$_TRAP_ERROR_FILE\"
                if [ ! -f \"\${_TRAP_ERROR_FILE}.printed\" ]; then
                    touch \"\${_TRAP_ERROR_FILE}.printed\"
                    _print_call_stack \"\$_src_exit\"
                fi
                # Pop everything we and the child added
                if [ \"\$_stack_lines_before\" -eq 0 ]; then
                    : > \"\$_TRAP_ERROR_FILE\"
                else
                    head -n \"\$_stack_lines_before\" \"\$_TRAP_ERROR_FILE\" > \"\${_TRAP_ERROR_FILE}.tmp\"
                    mv \"\${_TRAP_ERROR_FILE}.tmp\" \"\$_TRAP_ERROR_FILE\"
                fi
            fi
            [ -f \"\$_caller_eval_file\" ] && rm -f \"\$_caller_eval_file\"
            _trap_err_handled=1
            return \$_src_exit
        }

        # Success: apply any caller-scope assignments the child made via _caller_eval
        if [ -f \"\$_caller_eval_file\" ]; then
            . \"\$_caller_eval_file\"
            rm -f \"\$_caller_eval_file\"
        fi
    }"
}
