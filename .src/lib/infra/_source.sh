_source_init_baseline_vars() {
	_DOTFILES_BASELINE_VARS="$( (POSIXLY_CORRECT=1; set) | awk '
		BEGIN { in_sq = 0; in_dq = 0; in_arr = 0 }
		{
			line = $0; start = 1
			if (!in_sq && !in_dq && !in_arr) {
				eq = index(line, "=")
				if (eq > 1) {
					printf "%s ", substr(line, 1, eq - 1)
					start = eq + 1
				}
			}
			len = length(line)
			for (i = start; i <= len; i++) {
				c = substr(line, i, 1)
				if (in_sq) { if (c == "\047") in_sq = 0 }
				else if (in_dq) { if (c == "\\") i++; else if (c == "\"") in_dq = 0 }
				else {
					if (c == "\\") i++
					else if (c == "\047") in_sq = 1
					else if (c == "\"") in_dq = 1
					else if (!in_arr && i == start && c == "(") in_arr = 1
					else if (in_arr && c == ")") in_arr = 0
				}
			}
		}
	' )"
}

_source_prepare_caller_vars_file() {
	(POSIXLY_CORRECT=1; export -p; printf '__DOTFILES_SET_SEP__\n'; set) | awk -v base="${_DOTFILES_BASELINE_VARS:-}" '
		BEGIN {
			n = split(base, a, " ")
			for (i = 1; i <= n; i++) if (a[i] != "") skip[a[i]] = 1
			phase = 0; in_sq = 0; in_dq = 0; in_arr = 0; keep = 0
		}
		{
			line = $0; start = 1
			if (phase == 0) {
				if (!in_sq && !in_dq) {
					if (line == "__DOTFILES_SET_SEP__") { phase = 1; next }
					if (substr(line, 1, 7) == "export ") {
						rest = substr(line, 8)
						eq = index(rest, "=")
						if (eq > 1) { skip[substr(rest, 1, eq - 1)] = 1; start = 7 + eq + 1 }
						else { skip[rest] = 1; next }
					}
				}
				len = length(line)
				for (i = start; i <= len; i++) {
					c = substr(line, i, 1)
					if (in_sq) { if (c == "\047") in_sq = 0 }
					else if (in_dq) { if (c == "\\") i++; else if (c == "\"") in_dq = 0 }
					else {
						if (c == "\\") i++
						else if (c == "\047") in_sq = 1
						else if (c == "\"") in_dq = 1
					}
				}
				next
			}
			if (!in_sq && !in_dq && !in_arr) {
				eq = index(line, "=")
				if (eq > 1) {
					name = substr(line, 1, eq - 1)
					start = eq + 1
					keep = 1
					if (name in skip) keep = 0
					else if (name ~ /^(_dfs_|_src_exit$|_DOTFILES_|_TRAP_|_trap_|_SOURCE_|_throw_|_tp_|POSIXLY_CORRECT$|PIPESTATUS$|FUNCNAME$|BASH_|LINENO$|RANDOM$|SECONDS$|REPLY$|OPTIND$|OPTARG$|_$)/) keep = 0
				} else { keep = 0 }
			}
			if (keep) print line
			len = length(line)
			for (i = start; i <= len; i++) {
				c = substr(line, i, 1)
				if (in_sq) { if (c == "\047") in_sq = 0 }
				else if (in_dq) { if (c == "\\") i++; else if (c == "\"") in_dq = 0 }
				else {
					if (c == "\\") i++
					else if (c == "\047") in_sq = 1
					else if (c == "\"") in_dq = 1
					else if (!in_arr && i == start && c == "(") in_arr = 1
					else if (in_arr && c == ")") in_arr = 0
				}
			}
		}
	' > "$1"
}

_source() {
	_dfs_src_file="$1"
	_dfs_src_name="${_dfs_src_file##*/}"
	_dfs_src_name="${_dfs_src_name%.sh}"
	eval "$_dfs_src_name() {
		_trap_suppress_source_return=0
		_dfs_vars_file=\"\$(mktemp /tmp/_dotfiles_cv_XXXXXX)\"
		_src_exit=0

		_source_prepare_caller_vars_file \"\$_dfs_vars_file\"

		_DOTFILES_CALLER_VARS_FILE=\"\$_dfs_vars_file\" \"$_dfs_src_file\" \"\$@\" || _src_exit=\$?

		if [ \"\$_src_exit\" -ne 0 ]; then
			[ -f \"\$_dfs_vars_file\" ] && rm -f \"\$_dfs_vars_file\"
			if [ -n \"\${_TRAP_ERROR_FILE:-}\" ] && [ -s \"\$_TRAP_ERROR_FILE\" ]; then
				_trap_push_caller_frames \"\$_src_exit\"
				_trap_suppress_source_return=1
				if _trap_is_root_process; then
					_print_call_stack \"\$_src_exit\"
					: > \"\$_TRAP_ERROR_FILE\"
					rm -f \"\${_TRAP_ERROR_FILE}.msg\"
				fi
			fi
			return \"\$_src_exit\"
		fi

		if [ -f \"\$_dfs_vars_file\" ]; then
			if [ -s \"\$_dfs_vars_file\" ]; then
				. \"\$_dfs_vars_file\"
			fi
			rm -f \"\$_dfs_vars_file\"
		fi
		unset _dfs_vars_file _src_exit
	}"
	unset _dfs_src_file _dfs_src_name
}
