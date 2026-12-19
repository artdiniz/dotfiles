#!/usr/bin/env dotfiles
for _os in macos ubuntu ubuntu_desktop; do
	_rc=0
	"_is_$_os" || _rc=$?
	[ "$_rc" = "${1:-0}" ] && printf '%s\n' "$_os"
done
