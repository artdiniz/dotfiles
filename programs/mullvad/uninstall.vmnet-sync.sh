#!/usr/bin/env dotfiles

_is_macos

_label="com.artdiniz.vmnet-mullvad-sync"
_script_dst="/usr/local/bin/artdiniz-vmnet-mullvad-sync.sh"
_plist_dst="/Library/LaunchDaemons/com.artdiniz.vmnet-mullvad-sync.plist"
_log_dst="/var/log/com.artdiniz.vmnet-mullvad-sync.log"

sudo sh -c '
	set -eu
	launchctl bootout "system/$1" 2>/dev/null || true
	rm -f "$2" "$3" "$4"
' _ "$_label" "$_plist_dst" "$_script_dst" "$_log_dst"

printf 'Uninstalled system/%s (removed %s and %s)\n' "$_label" "$_script_dst" "$_plist_dst"
