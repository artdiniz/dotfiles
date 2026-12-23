#!/usr/bin/env dotfiles
# shellcheck disable=SC2088,SC2016

_SCRIPT_PATH="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"

_git_env_name=""
_git_user_name=""
_git_user_email=""
_git_ssh_key=""

_prompt_and_confirm "Git env (company name, personal, etc):" _git_env_name
[ -n "$_git_env_name" ] || _throw 1 "Git env name cannot be empty"
_prompt_and_confirm "Your name:" _git_user_name
_prompt_and_confirm "Your email (prefer github's noreply email):" _git_user_email
_prompt_and_confirm "SSH key path (optional, e.g. ~/.ssh/${_git_env_name}_ed25519):" _git_ssh_key

_env_file="$_SCRIPT_PATH/files/$_git_env_name/.gitconfig.private"
_envs_file="$_SCRIPT_PATH/files/.gitconfig_envs.private"
_links_file="$_SCRIPT_PATH/files_link.private.sh"

mkdir -p "$(dirname "$_env_file")"
_create_and_write_file "$_env_file" <<-GIT_CONFIG

	[user]
		name = $_git_user_name
		email = $_git_user_email

GIT_CONFIG

if [ -n "$_git_ssh_key" ]; then
	git config --file "$_env_file" core.sshCommand "ssh -i $_git_ssh_key -o IdentitiesOnly=yes"
fi

git config --file "$_envs_file" "includeIf.gitdir:~/workspace/$_git_env_name/.path" "~/workspace/$_git_env_name/.gitconfig"

[ -f "$_links_file" ] || printf '%s\n\n%s\n' '#!/usr/bin/env dotfiles' 'echo "$HOME/.gitconfig_envs"' > "$_links_file"
_link_line="echo \"$_git_env_name/.gitconfig -> \$HOME/workspace/$_git_env_name/.gitconfig\""
if ! grep -qxF "$_link_line" "$_links_file"; then
	printf '%s\n' "$_link_line" >> "$_links_file"
fi
chmod +x "$_links_file"

printf "\n%s\n\n" "Created: $(_parse_to_path_with_tilde "$_env_file")"
