#!/usr/bin/env dotfiles

_bp_program_path="${1:-}"
_bp_target_path="${2:-}"

[ -n "$_bp_program_path" ] || _throw 1 "Missing program path"
[ -n "$_bp_target_path" ] || _throw 1 "Missing target path"

# shellcheck disable=SC2088
case "$_bp_target_path" in
	"~") _bp_target_path="$HOME" ;;
	"~/"*) _bp_target_path="$HOME/${_bp_target_path#~/}" ;;
	/*) ;;
	*) _bp_target_path="$PWD/$_bp_target_path" ;;
esac

_bp_dir="$(dirname -- "$_bp_target_path")"
_bp_base="$(basename -- "$_bp_target_path")"
if [ -d "$_bp_dir" ]; then
	_bp_dir="$(CDPATH='' cd -- "$_bp_dir" && pwd)"
fi

case "$_bp_dir" in
	/) _bp_abs="/$_bp_base" ;;
	*) _bp_abs="${_bp_dir%/}/$_bp_base" ;;
esac

while :; do
	case "$_bp_abs" in
		*//*) _bp_abs="${_bp_abs%%//*}/${_bp_abs#*//}" ;;
		*) break ;;
	esac
done

[ "$_bp_abs" != "/" ] || _throw 1 "Target path cannot be /"

printf '%s/backup/%s\n' "${_bp_program_path%/}" "${_bp_abs#/}"
