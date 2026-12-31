#!/bin/sh
set -eu

_TEST_SELF_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
_REPO_ROOT="$(CDPATH='' cd -- "$_TEST_SELF_DIR/.." && pwd)"
_TEST_DIR="$(mktemp -d /tmp/_dotfiles_backup_test_XXXXXX)"
trap 'rm -rf "$_TEST_DIR"' EXIT

_PASS_COUNT=0
_FAIL_COUNT=0
_LAST_RC=0
_LAST_OUT=""
_LAST_ERR=""
_TEST_ERRORS=""

_add_err() {
	if [ -n "$_TEST_ERRORS" ]; then
		_TEST_ERRORS="$_TEST_ERRORS
  - $1"
	else
		_TEST_ERRORS="  - $1"
	fi
}

_assert_rc() {
	if [ "$_LAST_RC" -ne "$1" ]; then
		_add_err "expected rc=$1, got rc=$_LAST_RC (stderr=[$_LAST_ERR])"
	fi
}

_assert_file_eq() {
	if [ ! -f "$1" ]; then
		_add_err "expected regular file: $1"
		return
	fi
	_act="$(cat "$1"; printf x)"
	_act="${_act%x}"
	if [ "$_act" != "$2" ]; then
		_add_err "file $1 expected [$_act] to equal [$2]"
	fi
}

_assert_file_empty() {
	if [ ! -f "$1" ]; then
		_add_err "expected empty regular file: $1"
		return
	fi
	if [ -s "$1" ]; then
		_add_err "expected 0-byte empty file: $1 (got [$(cat "$1")])"
	fi
}

_assert_contains() {
	case "$1" in
		*"$2"*) ;;
		*) _add_err "expected output to contain [$2], got [$1]" ;;
	esac
}

_run_clean() {
	_out_f="$_TEST_DIR/_last.out"
	_err_f="$_TEST_DIR/_last.err"
	_LAST_RC=0
	env \
		-u _TRAP_ERROR_FILE \
		-u _DOTFILES_ROOT_PID \
		-u _DOTFILES_IS_ROOT_PROCESS \
		-u BASH_ENV \
		-u DOTFILES_ENV_FILE \
		-u _DOTFILES_CALLER_VARS_FILE \
		-u _DOTFILES_STRICT_MODE \
		"$@" >"$_out_f" 2>"$_err_f" </dev/null || _LAST_RC=$?
	_LAST_OUT="$(cat "$_out_f"; printf x)"
	_LAST_OUT="${_LAST_OUT%x}"
	_LAST_ERR="$(cat "$_err_f"; printf x)"
	_LAST_ERR="${_LAST_ERR%x}"
}

_run_pty() {
	_out_f="$_TEST_DIR/_last.out"
	_err_f="$_TEST_DIR/_last.err"
	_LAST_RC="$(python3 - "$_out_f" "$_err_f" "$@" <<-'PYEOF'
import fcntl, os, pty, select, subprocess, sys, termios, time

out_f, err_f = sys.argv[1:3]
rest = sys.argv[3:]
sep = rest.index("--")
cmd = rest[:sep]
pair_args = rest[sep + 1:]
pairs = [
    (pair_args[i].encode(), pair_args[i + 1].replace("\\n", "\n").encode())
    for i in range(0, len(pair_args), 2)
]

env = os.environ.copy()
for k in (
    "_TRAP_ERROR_FILE",
    "_DOTFILES_ROOT_PID",
    "_DOTFILES_IS_ROOT_PROCESS",
    "BASH_ENV",
    "DOTFILES_ENV_FILE",
    "_DOTFILES_CALLER_VARS_FILE",
    "_DOTFILES_STRICT_MODE",
):
    env.pop(k, None)

master, slave = pty.openpty()

def setup_ctty():
    os.setsid()
    fcntl.ioctl(slave, termios.TIOCSCTTY, 0)

p = subprocess.Popen(
    cmd,
    stdin=slave,
    stdout=slave,
    stderr=subprocess.PIPE,
    env=env,
    preexec_fn=setup_ctty,
    close_fds=True,
)
os.close(slave)

out_buf = b""
err_buf = b""
seen_buf = b""
scan_pos = 0
step = 0
deadline = time.time() + 15.0
open_fds = [master, p.stderr]

while open_fds and time.time() < deadline:
    r, _, _ = select.select(open_fds, [], [], 0.05)
    if not r:
        if p.poll() is not None and master in open_fds:
            r2, _, _ = select.select(open_fds, [], [], 0.02)
            if not r2:
                break
            r = r2
        else:
            continue
    for fd in list(r):
        try:
            chunk = os.read(fd, 4096) if fd == master else p.stderr.read1(4096)
        except OSError:
            chunk = b""
        if not chunk:
            open_fds.remove(fd)
            continue
        if fd == master:
            out_buf += chunk
        else:
            err_buf += chunk
        seen_buf += chunk
        while step < len(pairs):
            exp_b, send_b = pairs[step]
            idx = seen_buf.find(exp_b, scan_pos)
            if idx == -1:
                break
            os.write(master, send_b)
            scan_pos = idx + len(exp_b)
            step += 1

try:
    os.close(master)
except OSError:
    pass

if p.poll() is None:
    p.kill()
rc = p.wait()
err_buf += p.stderr.read()

with open(out_f, "wb") as f:
    f.write(out_buf)
with open(err_f, "wb") as f:
    f.write(err_buf)

print(rc)
PYEOF
)"
	_LAST_OUT="$(cat "$_out_f"; printf x)"
	_LAST_OUT="${_LAST_OUT%x}"
	_LAST_ERR="$(cat "$_err_f"; printf x)"
	_LAST_ERR="${_LAST_ERR%x}"
}

_setup_fake_repo() {
	_fake_repo="$1/repo"
	_fake_home="$1/home"
	mkdir -p "$_fake_repo/programs/.dotfiles" "$_fake_home"
	cp -R "$_REPO_ROOT/.src" "$_fake_repo/.src"
	cp -R "$_REPO_ROOT/programs/.dotfiles/files" "$_fake_repo/programs/.dotfiles/files"
	chmod +x "$_fake_repo/programs/.dotfiles/files/dotfiles" "$_fake_repo/.src/backup.sh"
	_fake_dotfiles="$_fake_repo/programs/.dotfiles/files/dotfiles"
	_node_dir="$(dirname -- "$(command -v node)")"
	_minimal_path="/usr/bin:/bin:/usr/sbin:/sbin:$_node_dir"
}

_json_read_rc() {
	_jr_file="$1"
	_jr_prop="$2"
	_jr_rc=0
	_jr_out="$("$_fake_repo/.src/lib/infra/_json_utils.js.sh" read "$(cat "$_jr_file")" "$_jr_prop" 2>/dev/null)" || _jr_rc=$?
	printf '%s\n' "$_jr_rc:$_jr_out"
}

_run_test() {
	_t_name="$1"
	_t_fn="$2"
	_TEST_ERRORS=""
	"$_t_fn"
	if [ -z "$_TEST_ERRORS" ]; then
		_PASS_COUNT=$((_PASS_COUNT + 1))
		printf 'PASS %s\n' "$_t_name"
	else
		_FAIL_COUNT=$((_FAIL_COUNT + 1))
		printf 'FAIL %s\n%s\n' "$_t_name" "$_TEST_ERRORS" >&2
	fi
}

test_cli_and_gitignore() {
	_case="$_TEST_DIR/cli"
	_setup_fake_repo "$_case"
	mkdir -p "$_fake_repo/programs/empty"

	_run_clean env PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" --help
	_assert_rc 0
	_assert_contains "$_LAST_OUT" "backup.sh [create] <program>"
	_assert_contains "$_LAST_OUT" "backup.sh restore <program>"

	_run_clean env PATH="$_minimal_path" "$_fake_repo/.src/backup.sh"
	_assert_rc 2

	_run_clean env PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" bogus demo
	_assert_rc 2

	_run_clean env PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" restore empty
	_assert_rc 1
	_assert_contains "$_LAST_ERR" "No backup directory found"

	if ! git -C "$_REPO_ROOT" check-ignore -q "programs/dia/backup/foo"; then
		_add_err "expected programs/dia/backup/foo to be gitignored"
	fi
	if git -C "$_REPO_ROOT" check-ignore -q ".src/backup.sh"; then
		_add_err "did NOT expect .src/backup.sh to be gitignored"
	fi
	if git -C "$_REPO_ROOT" check-ignore -q "programs/vscode/backup.extensions.sh"; then
		_add_err "did NOT expect programs/vscode/backup.extensions.sh to be gitignored"
	fi
}

test_runners_mirrored_backups() {
	_case="$_TEST_DIR/runners"
	_setup_fake_repo "$_case"
	_prog="$_fake_repo/programs/demo"
	mkdir -p "$_prog/files/sub" "$_fake_home/App Support/Demo" "$_fake_home/nested/dir" "$_fake_home/cfg"

	# files_link target with spaces, src_rel -> dest, and .private source
	_link_target="$_fake_home/App Support/Demo/my conf.txt"
	printf 'repo-secret\n' > "$_prog/files/sub/conf.txt.private"
	printf 'orig-link\n' > "$_link_target"
	printf '#!/usr/bin/env dotfiles\n\necho "sub/conf.txt -> %s"\n' "$_link_target" > "$_prog/files_link.sh"
	chmod +x "$_prog/files_link.sh"

	_run_pty env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_dotfiles" "$_fake_repo/.src/files_link.sh" demo -- \
		"Back it up and overwrite it?" 'y\n'
	_assert_rc 0
	_link_backup="$_prog/backup/${_link_target#/}"
	_assert_file_eq "$_link_backup" "orig-link
"
	_prog_phys="$(CDPATH='' cd -P -- "$_prog" && pwd -P)"
	if [ ! -L "$_link_target" ] || [ "$(readlink "$_link_target")" != "$_prog_phys/files/sub/conf.txt.private" ]; then
		_add_err "expected symlink at $_link_target -> $_prog_phys/files/sub/conf.txt.private (got [$(readlink "$_link_target" 2>/dev/null || printf '<none>')])"
	fi

	# files_copy target in nested directory
	_copy_target="$_fake_home/nested/dir/copied.txt"
	printf 'repo-copy\n' > "$_prog/files/copied.txt"
	printf 'orig-copy\n' > "$_copy_target"
	printf '#!/usr/bin/env dotfiles\n\necho "%s"\n' "$_copy_target" > "$_prog/files_copy.sh"
	chmod +x "$_prog/files_copy.sh"

	_run_pty env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_dotfiles" "$_fake_repo/.src/files_copy.sh" demo -- \
		"Back it up and overwrite it?" 'y\n'
	_assert_rc 0
	_copy_backup="$_prog/backup/${_copy_target#/}"
	_assert_file_eq "$_copy_backup" "orig-copy
"
	_assert_file_eq "$_copy_target" "repo-copy
"

	# files_modify target with one existing key and one absent key
	_mod_target="$_fake_home/cfg/Preferences"
	printf '{"existing":"old","keep":true}\n' > "$_mod_target"
	printf '"new"\n' > "$_prog/files/Preferences.existing"
	printf '{"enabled":1}\n' > "$_prog/files/Preferences.nested.added"
	printf '#!/usr/bin/env dotfiles\n\necho "%s"\n' "$_mod_target" > "$_prog/files_modify.sh"
	chmod +x "$_prog/files_modify.sh"

	_run_pty env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_dotfiles" "$_fake_repo/.src/files_modify.sh" demo -- \
		"Back it up and overwrite it?" 'y\n' \
		"Back it up and overwrite it?" 'y\n'
	_assert_rc 0
	_mod_backup="$_prog/backup/${_mod_target#/}"
	_assert_file_eq "${_mod_backup}.existing" '"old"
'
	_assert_file_empty "${_mod_backup}.nested.added"
	if [ ! -f "$_mod_backup" ]; then
		_add_err "expected full-file backup at $_mod_backup"
	fi
}

test_backup_create_and_restore_full_and_props() {
	_case="$_TEST_DIR/create_restore"
	_setup_fake_repo "$_case"
	_prog="$_fake_repo/programs/app"
	mkdir -p "$_prog/files" "$_fake_home/dir with space" "$_fake_home/copy/sub" "$_fake_home/mod/Profile 1"

	_link_target="$_fake_home/dir with space/settings.conf"
	_copy_target="$_fake_home/copy/sub/data.txt"
	_mod_target="$_fake_home/mod/Profile 1/Preferences"
	_custom_marker="$_case/custom_ran"

	printf 'repo-link\n' > "$_prog/files/settings.conf"
	printf 'orig-link\n' > "$_link_target"
	printf '#!/usr/bin/env dotfiles\n\necho "%s"\n' "$_link_target" > "$_prog/files_link.sh"

	printf 'repo-copy\n' > "$_prog/files/data.txt"
	printf 'orig-copy\n' > "$_copy_target"
	printf '#!/usr/bin/env dotfiles\n\necho "%s"\n' "$_copy_target" > "$_prog/files_copy.sh"

	printf '{"profile":{"name":"main"},"existing":"old","other":123}\n' > "$_mod_target"
	printf '"new"\n' > "$_prog/files/Preferences.existing"
	printf 'true\n' > "$_prog/files/Preferences.added.flag"
	printf '#!/usr/bin/env dotfiles\n\necho "%s"\n' "$_mod_target" > "$_prog/files_modify.sh"

	printf '#!/usr/bin/env dotfiles\n\nprintf "ok\\n" > "%s"\n' "$_custom_marker" > "$_prog/backup.custom.sh"
	chmod +x "$_prog/files_link.sh" "$_prog/files_copy.sh" "$_prog/files_modify.sh" "$_prog/backup.custom.sh"

	# 1. backup.sh create directly (no dotfiles in PATH) including custom backup*.sh
	_run_pty env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" create app -- \
		"CONTINUE" '1\n' \
		"CONTINUE" '2\n'
	_assert_rc 0
	_assert_file_eq "$_custom_marker" "ok
"

	_link_backup="$_prog/backup/${_link_target#/}"
	_copy_backup="$_prog/backup/${_copy_target#/}"
	_mod_backup="$_prog/backup/${_mod_target#/}"

	_assert_file_eq "$_link_backup" "orig-link
"
	_assert_file_eq "$_copy_backup" "orig-copy
"
	_assert_file_eq "$_mod_backup" '{"profile":{"name":"main"},"existing":"old","other":123}
'
	_assert_file_eq "${_mod_backup}.existing" '"old"
'
	_assert_file_empty "${_mod_backup}.added.flag"

	# 2. Replace link_target with symlink to repo source, then run shorthand backup.sh <prog>
	#    Verify already-linked target is skipped and does NOT clobber original backup.
	rm -f "$_prog/backup.custom.sh"
	rm -f "$_link_target"
	ln -s "$_prog/files/settings.conf" "$_link_target"
	_run_clean env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" app
	_assert_rc 0
	_assert_contains "$_LAST_OUT" "Skipping already-linked"
	_assert_file_eq "$_link_backup" "orig-link
"

	# Simulate post-install state + unrelated runtime edit in Preferences
	printf 'modified-copy\n' > "$_copy_target"
	printf '{"profile":{"name":"main"},"existing":"new","added":{"flag":true},"other":999}\n' > "$_mod_target"

	# 3. Restore all: link (must unlink symlink, NOT overwrite repo file), copy, and modify props
	_run_pty env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" restore app -- \
		"Restore backup to" 'y\n' \
		"Restore backup to" 'y\n' \
		"Delete property" 'y\n' \
		"Restore property" 'y\n'
	_assert_rc 0

	if [ -L "$_link_target" ]; then
		_add_err "expected symlink at $_link_target to be replaced by regular file"
	fi
	_assert_file_eq "$_link_target" "orig-link
"
	_assert_file_eq "$_prog/files/settings.conf" "repo-link
"
	_assert_file_eq "$_copy_target" "orig-copy
"

	# Verify prop-level restore updated existing, deleted added.flag (rc=127), kept other=999
	if [ "$(_json_read_rc "$_mod_target" "existing")" != '0:"old"' ]; then
		_add_err "expected existing to be \"old\", got [$(_json_read_rc "$_mod_target" "existing")]"
	fi
	case "$(_json_read_rc "$_mod_target" "added.flag")" in
		127:*) ;;
		*) _add_err "expected added.flag to be deleted (rc=127), got [$(_json_read_rc "$_mod_target" "added.flag")]" ;;
	esac
	if [ "$(_json_read_rc "$_mod_target" "other")" != "0:999" ]; then
		_add_err "expected unrelated runtime change other=999 to be preserved, got [$(_json_read_rc "$_mod_target" "other")]"
	fi

	# Verify all backup files are kept after restore
	for _bk in "$_link_backup" "$_copy_backup" "$_mod_backup" "${_mod_backup}.existing" "${_mod_backup}.added.flag"; do
		if [ ! -f "$_bk" ]; then
			_add_err "expected backup file to be kept after restore: $_bk"
		fi
	done

	# 4. Full-file fallback when user declines props and confirms full-file restore
	_run_pty env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" restore app -- \
		"Restore backup to" 'n\n' \
		"Restore backup to" 'n\n' \
		"Delete property" 'n\n' \
		"Restore property" 'n\n' \
		"Restore full file backup to" 'y\n'
	_assert_rc 0
	_assert_file_eq "$_mod_target" '{"profile":{"name":"main"},"existing":"old","other":123}
'

	# 5. Full-file restore when target file and parent directory were deleted beforehand
	rm -rf "$_fake_home/mod/Profile 1"
	_run_pty env HOME="$_fake_home" PATH="$_minimal_path" "$_fake_repo/.src/backup.sh" restore app -- \
		"Restore backup to" 'n\n' \
		"Restore backup to" 'n\n' \
		"Restore full file backup to" 'y\n'
	_assert_rc 0
	_assert_file_eq "$_mod_target" '{"profile":{"name":"main"},"existing":"old","other":123}
'
	if [ ! -f "$_mod_backup" ]; then
		_add_err "expected full-file backup to remain after restoring deleted target"
	fi
}

printf 'Running backup/restore test suite (shell=%s)\n\n' "${_DOTFILES_SHELL:-default}"
_run_test "1. CLI usage, errors, and .gitignore" test_cli_and_gitignore
_run_test "2. files_link/files_copy/files_modify mirrored backups" test_runners_mirrored_backups
_run_test "3. backup.sh create and restore (full + prop + deletion)" test_backup_create_and_restore_full_and_props

printf '\nSummary: %d passed, %d failed\n' "$_PASS_COUNT" "$_FAIL_COUNT"
[ "$_FAIL_COUNT" -eq 0 ]
