#!/usr/bin/env dotfiles

_is_macos

_SCRIPT_PATH="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
_label="com.artdiniz.vmnet-mullvad-sync"
_script_src="$_SCRIPT_PATH/files/artdiniz-vmnet-mullvad-sync.sh"
_plist_src="$_SCRIPT_PATH/files/com.artdiniz.vmnet-mullvad-sync.plist"
_script_dst="/usr/local/bin/artdiniz-vmnet-mullvad-sync.sh"
_plist_dst="/Library/LaunchDaemons/com.artdiniz.vmnet-mullvad-sync.plist"

[ -f "$_script_src" ] || _throw 1 "Missing helper script: $_script_src"
[ -f "$_plist_src" ] || _throw 1 "Missing LaunchDaemon plist: $_plist_src"
plutil -lint "$_plist_src" >/dev/null || _throw 1 "Invalid plist: $_plist_src"

sudo sh -c '
	set -eu
	if launchctl bootout "system/$1" 2>/dev/null; then
		sleep 1
	fi
	install -d -m 0755 -o root -g wheel /usr/local/bin
	install -m 0755 -o root -g wheel "$2" "$3"
	install -m 0644 -o root -g wheel "$4" "$5"
	launchctl enable "system/$1"
	launchctl bootstrap system "$5"
' _ "$_label" "$_script_src" "$_script_dst" "$_plist_src" "$_plist_dst"

printf 'Installed %s\n' "$_script_dst"
printf 'Installed %s\n' "$_plist_dst"
printf 'Bootstrapped LaunchDaemon: system/%s\n' "$_label"
