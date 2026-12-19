_export() {
	_dfs_exp_name="$1"
	case "$_dfs_exp_name" in
		''|[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_]*|*[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_]*)
			printf '_export: invalid variable name: %s\n' "$_dfs_exp_name" >&2
			unset _dfs_exp_name
			return 1
			;;
	esac

	case "$2" in
		*\'*)
			_dfs_exp_rest="$2"
			_dfs_exp_quoted="'"
			while :; do
				case "$_dfs_exp_rest" in
					*\'*)
						_dfs_exp_quoted="${_dfs_exp_quoted}${_dfs_exp_rest%%\'*}'\\''"
						_dfs_exp_rest="${_dfs_exp_rest#*\'}"
						;;
					*)
						_dfs_exp_quoted="${_dfs_exp_quoted}${_dfs_exp_rest}'"
						break
						;;
				esac
			done
			;;
		*)
			_dfs_exp_quoted="'$2'"
			;;
	esac

	eval "$_dfs_exp_name=$_dfs_exp_quoted"

	if [ -n "${_DOTFILES_CALLER_OUT_FILE:-}" ]; then
		printf '%s=%s\n' "$_dfs_exp_name" "$_dfs_exp_quoted" >> "$_DOTFILES_CALLER_OUT_FILE"
	fi

	unset _dfs_exp_name _dfs_exp_rest _dfs_exp_quoted
}
