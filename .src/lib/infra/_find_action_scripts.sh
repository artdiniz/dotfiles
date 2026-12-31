#!/usr/bin/env dotfiles

_fas_dir="$1"
_fas_action="$2"
_fas_ext="${3:-sh}"

[ -n "$_fas_dir" ] || _throw 1 "Missing program directory"
[ -n "$_fas_action" ] || _throw 1 "Missing action name"
[ -d "$_fas_dir" ] || exit 0

for _fas_entry in "$_fas_dir"/*; do
	[ -f "$_fas_entry" ] || continue
	_fas_name="${_fas_entry##*/}"
	case "$_fas_name" in
		*."$_fas_ext") _fas_stem="${_fas_name%."$_fas_ext"}" ;;
		*) continue ;;
	esac
	case ".${_fas_stem}." in
		*."$_fas_action".*) ;;
		*) continue ;;
	esac

	_fas_has_os=0
	_fas_os_ok=0
	case ".${_fas_stem}." in
		*.macos.*) _fas_has_os=1; if _is_macos; then _fas_os_ok=1; fi ;;
	esac
	case ".${_fas_stem}." in
		*.ubuntu.*) _fas_has_os=1; if _is_ubuntu; then _fas_os_ok=1; fi ;;
	esac
	case ".${_fas_stem}." in
		*.ubuntu_desktop.*) _fas_has_os=1; if _is_ubuntu_desktop; then _fas_os_ok=1; fi ;;
	esac
	if [ "$_fas_has_os" -eq 1 ] && [ "$_fas_os_ok" -eq 0 ]; then
		continue
	fi
	printf '%s\n' "$_fas_entry"
done
