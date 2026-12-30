#!/usr/bin/env dotfiles
# shellcheck disable=SC2088,SC2016

_git_env_name=""
_git_user_name=""
_git_user_email=""

_prompt_and_confirm "Git env (company name, personal, etc):" _git_env_name
[ -n "$_git_env_name" ] || _throw 1 "Git env name cannot be empty"
_prompt_and_confirm "Your name:" _git_user_name
_prompt_and_confirm "Your email (prefer github's noreply email):" _git_user_email
_git_ssh_key="~/.ssh/${_git_env_name}_ed25519"
_prompt_and_confirm "SSH key path:" _git_ssh_key

_env_file="$_DOTFILES_DIR/programs/git/files/$_git_env_name/.gitconfig.private"
_envs_file="$_DOTFILES_DIR/programs/git/files/.gitconfig_envs.private"
_links_file="$_DOTFILES_DIR/programs/git/files_link.private.sh"

mkdir -p "$(dirname "$_env_file")"
_create_and_write_file "$_env_file" <<-GIT_CONFIG

	[user]
		name = $_git_user_name
		email = $_git_user_email

GIT_CONFIG

if [ -n "$_git_ssh_key" ]; then
	_git_ssh_key_path="$_git_ssh_key"
	case "$_git_ssh_key_path" in
		"~") _git_ssh_key_path="$HOME" ;;
		"~/"*) _git_ssh_key_path="$HOME/${_git_ssh_key_path#"~/"}" ;;
	esac
	_git_ssh_cmd="ssh -i $_git_ssh_key -o IdentitiesOnly=yes"
	if [ ! -f "$_git_ssh_key_path" ]; then
		if _confirm "SSH key not found at $_git_ssh_key. Generate it now?" "y"; then
			# shellcheck disable=SC2174
			mkdir -p -m 700 "$(dirname -- "$_git_ssh_key_path")"
			ssh-keygen -t ed25519 -C "$_git_user_email" -f "$_git_ssh_key_path" < /dev/tty
			if ! ssh-keygen -y -P "" -f "$_git_ssh_key_path" >/dev/null 2>&1; then
				if _is_macos; then
					ssh-add --apple-use-keychain "$_git_ssh_key_path" < /dev/tty
					_git_ssh_cmd="$_git_ssh_cmd -o AddKeysToAgent=yes -o UseKeychain=yes"
				elif [ -n "${SSH_AUTH_SOCK:-}" ]; then
					ssh-add "$_git_ssh_key_path" < /dev/tty
				else
					printf '\nPassphrase set. Add key to agent in your shell:\n  eval "$(ssh-agent -s)" && ssh-add %s\n' "$_git_ssh_key"
				fi
			fi
			printf "\nPublic key (%s.pub):\n" "$_git_ssh_key"
			cat "${_git_ssh_key_path}.pub"
			printf "\nAdd it to GitHub: https://github.com/settings/ssh/new\n\n"
		fi
	fi
	git config --file "$_env_file" core.sshCommand "$_git_ssh_cmd"
fi

git config --file "$_envs_file" "includeIf.gitdir:~/workspace/$_git_env_name/.path" "~/workspace/$_git_env_name/.gitconfig"

[ -f "$_links_file" ] || printf '%s\n\n%s\n' '#!/usr/bin/env dotfiles' 'echo "$HOME/.gitconfig_envs"' > "$_links_file"
_link_line="echo \"$_git_env_name/.gitconfig -> \$HOME/workspace/$_git_env_name/.gitconfig\""
if ! grep -qxF "$_link_line" "$_links_file"; then
	printf '%s\n' "$_link_line" >> "$_links_file"
fi
chmod +x "$_links_file"

printf "\n%s\n\n" "Created: $(_parse_to_path_with_tilde "$_env_file")"
