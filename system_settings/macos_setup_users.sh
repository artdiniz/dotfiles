#!/usr/bin/env dotfiles

_is_macos

_current_user="$(id -un)"
dseditgroup -o checkmember -m "$_current_user" admin >/dev/null 2>&1 || _throw 1 "Current user '$_current_user' must be an administrator."

_mode=""
_select_alternative "Setup macOS users (running as admin '$_current_user'):" _mode \
	"create_admin" "Create separate Admin user (and optionally demote '$_current_user' to Standard)" \
	"create_daily" "Create Standard daily user (keeping '$_current_user' as Admin)"

case "$_mode" in
	create_admin) _new_user="macadmin"; _full_name="Mac Admin"; _role_label="Admin" ;;
	create_daily) _new_user=""; _full_name=""; _role_label="Standard daily" ;;
	*) _throw 1 "Unsupported mode: $_mode" ;;
esac

_prompt_and_confirm "New $_role_label username:" _new_user
[ -n "$_new_user" ] || _throw 1 "Username cannot be empty."
if id "$_new_user" >/dev/null 2>&1; then
	_throw 1 "User '$_new_user' already exists."
fi

_full_name="${_full_name:-$_new_user}"
_prompt_and_confirm "New $_role_label full name:" _full_name
[ -n "$_full_name" ] || _throw 1 "Full name cannot be empty."

printf 'Creating %s user "%s" (prompted for %s password, then %s password)...\n' \
	"$_role_label" "$_new_user" "$_current_user" "$_new_user"

set -- -adminUser "$_current_user" -adminPassword - -addUser "$_new_user" -fullName "$_full_name" -password -
if [ "$_mode" = "create_admin" ]; then
	set -- "$@" -admin
fi
sudo sysadminctl "$@"

id "$_new_user" >/dev/null 2>&1 || _throw 1 "Failed to create user '$_new_user'."
_token_status="$(sysadminctl -secureTokenStatus "$_new_user" 2>&1 || true)"
printf '%s\n' "$_token_status"

if [ "$_mode" = "create_admin" ]; then
	dseditgroup -o checkmember -m "$_new_user" admin >/dev/null 2>&1 || _throw 1 "'$_new_user' is not in admin; refusing to demote '$_current_user'."
	_string_contains "$_token_status" "ENABLED" || _throw 1 "Secure Token not enabled for '$_new_user'; refusing to demote '$_current_user'."
	if _confirm "Demote '$_current_user' to Standard now? (Recommend testing '$_new_user' login and running macos_sudo_touchid_only.sh first)" "n"; then
		sudo dseditgroup -o edit -d "$_current_user" -t user admin
		printf 'Demoted "%s" to Standard. Log out or restart for full effect.\n' "$_current_user"
	else
		printf 'Skipped demotion. Later run: sudo dseditgroup -o edit -d %s -t user admin\n' "$_current_user"
	fi
else
	printf 'Created Standard user "%s". Next: run ./system_settings/macos_sudo_touchid_only.sh for %s if desired.\n' "$_new_user" "$_new_user"
fi
