#!/bin/sh
set -eu

_SELF_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
_REPO_ROOT="$(CDPATH='' cd -- "$_SELF_DIR/.." && pwd)"

_force_setup=0
_skip_setup=0
while [ "$#" -gt 0 ]; do
	case "$1" in
		--force-setup)
			_force_setup=1
			;;
		--skip-setup)
			_skip_setup=1
			;;
		*)
			printf 'Usage: %s [--force-setup | --skip-setup]\n' "$0" >&2
			exit 2
			;;
	esac
	shift
done

if [ "$_skip_setup" -eq 0 ]; then
	if [ "$_force_setup" -eq 1 ]; then
		"$_SELF_DIR/test_setup.sh" --force
	else
		"$_SELF_DIR/test_setup.sh"
	fi
fi

_OVERALL_RC=0

# 1. Static analysis (plain shellcheck using .shellcheckrc shell=sh)
if command -v shellcheck >/dev/null 2>&1; then
	printf '=== shellcheck ===\n'
	_sc_list="$(git -C "$_REPO_ROOT" ls-files -co --exclude-standard -- 'install.sh' '.src/*.sh' 'programs/*.sh' 'shell/*.sh')"
	if (
		cd "$_REPO_ROOT"
		set -- programs/.dotfiles/files/dotfiles
		while IFS= read -r _sc_file; do
			case "$_sc_file" in
				''|*.js.sh) continue ;;
			esac
			[ -f "$_sc_file" ] || continue
			set -- "$@" "$_sc_file"
		done <<EOF
$_sc_list
EOF
		shellcheck "$@"
	); then
		printf 'PASS shellcheck\n\n'
	else
		printf 'FAIL shellcheck\n\n' >&2
		_OVERALL_RC=1
	fi
else
	printf 'SKIP shellcheck (not installed)\n\n'
fi

# 2. Error-handling test suite (all available shells)
printf '=== error_handling.test.sh --all ===\n'
if "$_REPO_ROOT/.src/lib/error_handling/error_handling.test.sh" --all; then
	printf '\n'
else
	printf '\n'
	_OVERALL_RC=1
fi

# 3. View test scripts across all available shells
printf '=== view tests ===\n'
_DASH_BIN=""
if [ -x "$_REPO_ROOT/.test_env/bin/dash" ]; then
	_DASH_BIN="$_REPO_ROOT/.test_env/bin/dash"
elif [ -x /bin/dash ]; then
	_DASH_BIN="/bin/dash"
fi

set --
[ -n "$_DASH_BIN" ] && set -- "$@" "$_DASH_BIN"
set -- "$@" /bin/bash
[ -x "$_REPO_ROOT/.test_env/bin/bash" ] && set -- "$@" "$_REPO_ROOT/.test_env/bin/bash"

_view_pass=0
_view_fail=0
for _sh in "$@"; do
	for _vt in \
		.src/lib/view/_box.test.sh \
		.src/lib/view/__engine/_parse_border_description_syntax.test.sh \
		.src/lib/view/__engine/_clock_wise_set_values.test.sh
	do
		if PATH="$_REPO_ROOT/programs/.dotfiles/files:$PATH" _DOTFILES_SHELL="$_sh" "$_REPO_ROOT/$_vt" >/dev/null; then
			printf 'PASS %s (%s)\n' "$_vt" "$_sh"
			_view_pass=$((_view_pass + 1))
		else
			printf 'FAIL %s (%s)\n' "$_vt" "$_sh" >&2
			_view_fail=$((_view_fail + 1))
			_OVERALL_RC=1
		fi
	done
done
printf '\nView summary: %d passed, %d failed\n\n' "$_view_pass" "$_view_fail"

# 4. Backup & restore tests across all available shells
printf '=== backup tests ===\n'
_backup_pass=0
_backup_fail=0
for _sh in "$@"; do
	if _DOTFILES_SHELL="$_sh" "$_REPO_ROOT/.src/backup.test.sh" >/dev/null; then
		printf 'PASS .src/backup.test.sh (%s)\n' "$_sh"
		_backup_pass=$((_backup_pass + 1))
	else
		printf 'FAIL .src/backup.test.sh (%s)\n' "$_sh" >&2
		_backup_fail=$((_backup_fail + 1))
		_OVERALL_RC=1
	fi
done
printf '\nBackup summary: %d passed, %d failed\n\n' "$_backup_pass" "$_backup_fail"

if [ "$_OVERALL_RC" -eq 0 ]; then
	printf 'ALL TESTS PASSED\n'
else
	printf 'TESTS FAILED\n' >&2
fi
exit "$_OVERALL_RC"
