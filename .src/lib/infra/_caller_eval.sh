_caller_eval() {
	_ce_name="$1"
	_ce_value="$2"

	# POSIX-safe single-quote escaping: each ' inside the value becomes '\''
	# Sentinel-byte trick to preserve trailing newlines through command substitution.
	_ce_escaped="$(printf '%s' "$_ce_value" | sed "s/'/'\\\\''/g"; printf x)"
	_ce_escaped="${_ce_escaped%x}"
	_ce_assignment="$_ce_name='$_ce_escaped'"

	# When called from a _source'd subprocess, write the assignment to a file
	# that the caller's wrapper will source after the subprocess returns.
	# Otherwise (dot-sourced context), apply directly via eval.
	if [ -n "${_DOTFILES_CALLER_EVAL_FILE:-}" ]; then
		printf '%s\n' "$_ce_assignment" >> "$_DOTFILES_CALLER_EVAL_FILE"
	else
		eval "$_ce_assignment"
	fi
}
