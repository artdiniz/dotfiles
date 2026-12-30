#!/usr/bin/env dotfiles

_is_macos

if [ ! -f /usr/lib/pam/pam_tid.so.2 ] && [ ! -f /usr/lib/pam/pam_tid.so ]; then
	_throw 1 "Touch ID PAM module (pam_tid.so) not found."
fi

_SCRIPT_PATH="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
_pam_src="$_SCRIPT_PATH/files/sudo_tid_only"
_pam_dst="/etc/pam.d/sudo_tid_only"
_sudoers_dst="/etc/sudoers.d/sudo_tid_only"

_target_user="$(id -un)"
_prompt_and_confirm "Daily username to grant Touch ID-only sudo:" _target_user
[ -n "$_target_user" ] || _throw 1 "Username cannot be empty."
id "$_target_user" >/dev/null 2>&1 || _throw 1 "User '$_target_user' does not exist."

_tmp_sudoers="$(mktemp)"
# shellcheck disable=SC2329
_onexit() { rm -f "$_tmp_sudoers"; }

_create_and_write_file "$_tmp_sudoers" <<-EOF

	Defaults:$_target_user pam_service=sudo_tid_only, pam_login_service=sudo_tid_only, pam_askpass_service=sudo_tid_only, timestamp_timeout=0
	$_target_user ALL=(ALL) ALL
EOF

/usr/sbin/visudo -cf "$_tmp_sudoers" >/dev/null || _throw 1 "Generated sudoers file failed visudo validation."

printf 'Will install (leaving /etc/pam.d/sudo untouched for admin fallback):\n\n'
printf '%s\n' "$(_style "$_pam_dst" fg_underline)"
_box "– |" "1" "$(cat "$_pam_src")"
printf '\n%s\n' "$(_style "$_sudoers_dst" fg_underline)"
_box "– |" "1" "$(cat "$_tmp_sudoers")"
printf '\n'

if _confirm "Install these files with sudo?" "n"; then
	sudo sh -c 'install -m 0444 -o root -g wheel "$1" "$2" && install -m 0440 -o root -g wheel "$3" "$4"' \
		_ "$_pam_src" "$_pam_dst" "$_tmp_sudoers" "$_sudoers_dst"
	printf 'Installed %s and %s.\n' "$_pam_dst" "$_sudoers_dst"
	printf 'Test in a new terminal as %s: sudo -v (Touch ID works; Cancel / "Use Password..." is denied).\n' "$_target_user"
else
	printf 'Aborted.\n'
fi

rm -f "$_tmp_sudoers"
