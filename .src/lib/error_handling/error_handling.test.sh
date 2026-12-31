#!/usr/bin/env bash
# shellcheck shell=bash
# shellcheck disable=SC2016
set -u

_TEST_SELF_DIR="$(CDPATH='' cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
_REPO_ROOT="$(CDPATH='' cd -- "$_TEST_SELF_DIR/../../.." && pwd)"
_DOTFILES_BIN="$_REPO_ROOT/programs/.dotfiles/files/dotfiles"
export PATH="$_REPO_ROOT/programs/.dotfiles/files:$PATH"

_TEST_SHELL=""
_RUN_MODE=""
while [ "$#" -gt 0 ]; do
	case "$1" in
		--shell)
			_TEST_SHELL="$2"
			_RUN_MODE="single"
			shift 2
			;;
		--all)
			_RUN_MODE="all"
			shift
			;;
		--single)
			_RUN_MODE="single"
			shift
			;;
		*)
			printf 'Usage: %s [--all | --single | --shell <path>]\n' "$0" >&2
			exit 2
			;;
	esac
done

_LOCAL_DASH="$_REPO_ROOT/.test_env/bin/dash"
_LOCAL_BASH="$_REPO_ROOT/.test_env/bin/bash"

if [ -z "$_RUN_MODE" ]; then
	if [ -x "$_LOCAL_BASH" ] || [ -x "$_LOCAL_DASH" ]; then
		_RUN_MODE="all"
	else
		_RUN_MODE="single"
	fi
fi

if [ "$_RUN_MODE" = "all" ]; then
	_OVERALL_RC=0
	_DASH_BIN=""
	if [ -x "$_LOCAL_DASH" ]; then
		_DASH_BIN="$_LOCAL_DASH"
	elif [ -x /bin/dash ]; then
		_DASH_BIN="/bin/dash"
	fi

	if [ -n "$_DASH_BIN" ]; then
		"$0" --shell "$_DASH_BIN" || _OVERALL_RC=1
		printf '\n'
	fi

	"$0" --shell /bin/bash || _OVERALL_RC=1
	printf '\n'

	if [ -x "$_LOCAL_BASH" ]; then
		"$0" --shell "$_LOCAL_BASH" || _OVERALL_RC=1
	else
		printf 'Note: local bash 5 not found; run %s/.src/test_setup.sh to build local test shells.\n' "$_REPO_ROOT"
	fi
	exit "$_OVERALL_RC"
fi

_TEST_DIR="$(mktemp -d /tmp/_dotfiles_err_test_XXXXXX)"
trap 'rm -rf "$_TEST_DIR"' EXIT

_count_tmp_runtime_files() {
	local _count=0 _f _nullglob_was_set=0
	shopt -q nullglob && _nullglob_was_set=1
	shopt -s nullglob
	for _f in /tmp/_trap_err_* /tmp/_dotfiles_cv_*; do
		[ -e "$_f" ] && _count=$((_count + 1))
	done
	[ "$_nullglob_was_set" -eq 0 ] && shopt -u nullglob
	printf '%s' "$_count"
}

_PRE_TMP_RUNTIME_COUNT="$(_count_tmp_runtime_files)"

_PASS_COUNT=0
_FAIL_COUNT=0
_LAST_RC=0
_LAST_OUT=""
_LAST_ERR=""
_TEST_ERRORS=""

_write_script() {
	local _path="$_TEST_DIR/$1" _body="$2"
	mkdir -p "$(dirname -- "$_path")"
	printf '#!/usr/bin/env dotfiles\n%s\n' "$_body" > "$_path"
	chmod +x "$_path"
}

_write_raw_script() {
	local _path="$_TEST_DIR/$1" _body="$2"
	mkdir -p "$(dirname -- "$_path")"
	printf '%s\n' "$_body" > "$_path"
	chmod +x "$_path"
}

_run_clean() {
	local _out_f="$_TEST_DIR/_last.out"
	local _err_f="$_TEST_DIR/_last.err"
	local _env_args=(
		-u _TRAP_ERROR_FILE
		-u _DOTFILES_ROOT_PID
		-u _DOTFILES_IS_ROOT_PROCESS
		-u BASH_ENV
		-u DOTFILES_ENV_FILE
		-u _DOTFILES_CALLER_VARS_FILE
		-u _DOTFILES_STRICT_MODE
		-u _DOTFILES_SHELL
	)
	[ -n "$_TEST_SHELL" ] && _env_args+=("_DOTFILES_SHELL=$_TEST_SHELL")
	_LAST_RC=0
	_LAST_OUT=""
	_LAST_ERR=""
	env "${_env_args[@]}" "$@" >"$_out_f" 2>"$_err_f" </dev/null || _LAST_RC=$?
	IFS='' read -r -d '' _LAST_OUT < "$_out_f" || true
	IFS='' read -r -d '' _LAST_ERR < "$_err_f" || true
}

_run_dotfiles() {
	_run_clean "$_DOTFILES_BIN" "$@"
}

_run_dotfiles_stdin() {
	local _stdin_text="$1"
	shift
	local _in_f="$_TEST_DIR/_last.in"
	local _out_f="$_TEST_DIR/_last.out"
	local _err_f="$_TEST_DIR/_last.err"
	local _env_args=(
		-u _TRAP_ERROR_FILE
		-u _DOTFILES_ROOT_PID
		-u _DOTFILES_IS_ROOT_PROCESS
		-u BASH_ENV
		-u DOTFILES_ENV_FILE
		-u _DOTFILES_CALLER_VARS_FILE
		-u _DOTFILES_STRICT_MODE
		-u _DOTFILES_SHELL
	)
	[ -n "$_TEST_SHELL" ] && _env_args+=("_DOTFILES_SHELL=$_TEST_SHELL")
	printf '%s' "$_stdin_text" > "$_in_f"
	_LAST_RC=0
	_LAST_OUT=""
	_LAST_ERR=""
	env "${_env_args[@]}" "$_DOTFILES_BIN" "$@" >"$_out_f" 2>"$_err_f" <"$_in_f" || _LAST_RC=$?
	IFS='' read -r -d '' _LAST_OUT < "$_out_f" || true
	IFS='' read -r -d '' _LAST_ERR < "$_err_f" || true
}

_run_dotfiles_pty() {
	local _script="$1"
	shift
	local _out_f="$_TEST_DIR/_last.out"
	local _err_f="$_TEST_DIR/_last.err"
	_LAST_RC=0
	_LAST_OUT=""
	_LAST_ERR=""
	_LAST_RC="$(python3 - "$_DOTFILES_BIN" "$_script" "$_out_f" "$_err_f" "$_TEST_SHELL" "$@" <<-'PYEOF'
import fcntl, os, pty, select, subprocess, sys, termios, time

dotfiles_bin, script, out_f, err_f, test_shell = sys.argv[1:6]
args = sys.argv[6:]
pairs = [(args[i].encode(), args[i + 1].encode()) for i in range(0, len(args), 2)]

env = os.environ.copy()
for k in (
    "_TRAP_ERROR_FILE",
    "_DOTFILES_ROOT_PID",
    "_DOTFILES_IS_ROOT_PROCESS",
    "BASH_ENV",
    "DOTFILES_ENV_FILE",
    "_DOTFILES_CALLER_VARS_FILE",
    "_DOTFILES_STRICT_MODE",
    "_DOTFILES_SHELL",
):
    env.pop(k, None)
if test_shell:
    env["_DOTFILES_SHELL"] = test_shell

master, slave = pty.openpty()

def setup_ctty():
    os.setsid()
    fcntl.ioctl(slave, termios.TIOCSCTTY, 0)

p = subprocess.Popen(
    [dotfiles_bin, script],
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
deadline = time.time() + 10.0
open_fds = [master, p.stderr]

while open_fds and time.time() < deadline:
    r, _, _ = select.select(open_fds, [], [], 0.05)
    if not r:
        if p.poll() is not None and master in open_fds:
            # Allow one quick non-blocking drain after child exit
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
sys.stdout.write(str(rc))
PYEOF
)"
	IFS='' read -r -d '' _LAST_OUT < "$_out_f" || true
	IFS='' read -r -d '' _LAST_ERR < "$_err_f" || true
}

_run_dotfiles_no_tty() {
	if command -v setsid >/dev/null 2>&1; then
		_run_clean setsid "$_DOTFILES_BIN" "$@"
	elif command -v perl >/dev/null 2>&1; then
		_run_clean perl -MPOSIX=setsid -e 'setsid(); exec @ARGV' -- "$_DOTFILES_BIN" "$@"
	elif command -v python3 >/dev/null 2>&1; then
		_run_clean python3 -c 'import os, sys; os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' "$_DOTFILES_BIN" "$@"
	else
		_add_err "No setsid, perl, or python3 available to detach /dev/tty"
		return 1
	fi
}

_add_err() {
	_TEST_ERRORS="${_TEST_ERRORS}    - $1"$'\n'
}

_count_substr() {
	local _haystack="$1" _needle="$2" _count=0
	while [[ "$_haystack" == *"$_needle"* ]]; do
		_count=$((_count + 1))
		_haystack="${_haystack#*"$_needle"}"
	done
	printf '%s' "$_count"
}

_assert_rc() {
	local _expected="$1"
	if [ "$_LAST_RC" -ne "$_expected" ]; then
		_add_err "expected rc=$_expected, got rc=$_LAST_RC"
	fi
}

_assert_rc_nonzero() {
	if [ "$_LAST_RC" -eq 0 ]; then
		_add_err "expected non-zero rc, got rc=0"
	fi
}

_assert_stdout_eq() {
	local _expected="$1"
	if [ "$_LAST_OUT" != "$_expected" ]; then
		_add_err "expected stdout=[$_expected], got stdout=[$_LAST_OUT]"
	fi
}

_assert_stdout_contains() {
	local _substr="$1"
	if [[ "$_LAST_OUT" != *"$_substr"* ]]; then
		_add_err "expected stdout to contain [$_substr], got stdout=[$_LAST_OUT]"
	fi
}

_assert_stderr_empty() {
	if [ -n "$_LAST_ERR" ]; then
		_add_err "expected empty stderr, got stderr=[$_LAST_ERR]"
	fi
}

_assert_stderr_contains() {
	local _substr="$1"
	if [[ "$_LAST_ERR" != *"$_substr"* ]]; then
		_add_err "expected stderr to contain [$_substr], got stderr=[$_LAST_ERR]"
	fi
}

_assert_stderr_not_contains() {
	local _substr="$1"
	if [[ "$_LAST_ERR" == *"$_substr"* ]]; then
		_add_err "expected stderr NOT to contain [$_substr], got stderr=[$_LAST_ERR]"
	fi
}

_assert_stderr_count() {
	local _substr="$1" _expected="$2" _actual
	_actual="$(_count_substr "$_LAST_ERR" "$_substr")"
	if [ "$_actual" -ne "$_expected" ]; then
		_add_err "expected $_expected occurrence(s) of [$_substr] in stderr, got $_actual; stderr=[$_LAST_ERR]"
	fi
}

_assert_no_launcher_frame() {
	_assert_stderr_not_contains "programs/.dotfiles/files/dotfiles:"
}

_run_test() {
	local _title="$1" _fn="$2"
	_TEST_ERRORS=""
	"$_fn"
	if [ -z "$_TEST_ERRORS" ]; then
		_PASS_COUNT=$((_PASS_COUNT + 1))
		printf '\033[32mPASS\033[0m %s\n' "$_title"
	else
		_FAIL_COUNT=$((_FAIL_COUNT + 1))
		printf '\033[31mFAIL\033[0m %s\n%s' "$_title" "$_TEST_ERRORS"
	fi
}

# Detect which shell dotfiles resolves to
_write_script "_probe_shell.sh" 'if [ -n "${BASH_VERSION:-}" ]; then printf "bash:%s:%s" "${BASH_VERSION%%.*}" "$_DOTFILES_SHELL"; else printf "sh:0:%s" "$_DOTFILES_SHELL"; fi'
_run_dotfiles "$_TEST_DIR/_probe_shell.sh"
IFS=':' read -r _ACTIVE_SHELL_KIND _ACTIVE_BASH_MAJOR _ACTIVE_SHELL_BIN <<< "$_LAST_OUT"
_ACTIVE_SHELL_KIND="${_ACTIVE_SHELL_KIND:-sh}"
_ACTIVE_BASH_MAJOR="${_ACTIVE_BASH_MAJOR:-0}"
_ACTIVE_SHELL_BIN="${_ACTIVE_SHELL_BIN:-default}"

_is_bash() {
	[ "$_ACTIVE_SHELL_KIND" = "bash" ]
}

# =============================================================================
# 1. Top-level failures
# =============================================================================

test_top_level_false() {
	local _s="$_TEST_DIR/t1_false.sh"
	_write_script "t1_false.sh" "false"
	_run_dotfiles "$_s"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |1| exit code 1 at ${_s}:2"
		_assert_stderr_contains "error stack |@| exit code 1"
	fi
	_assert_no_launcher_frame
}

test_command_not_found() {
	local _s="$_TEST_DIR/t1_cnf.sh"
	_write_script "t1_cnf.sh" "nonexistent_dotfiles_cmd_xyz"
	_run_dotfiles "$_s"
	_assert_rc 127
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |1| exit code 127 at ${_s}:2"
		_assert_stderr_contains "error stack |@| exit code 127"
	fi
	_assert_no_launcher_frame
}

test_pipefail() {
	local _s="$_TEST_DIR/t1_pipe.sh"
	_write_script "t1_pipe.sh" "false | cat"
	_run_dotfiles "$_s"
	if _is_bash; then
		_assert_rc 1
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |1| exit code 1 at ${_s}:2"
	else
		_assert_rc 0
	fi
	_assert_no_launcher_frame
}

test_nonzero_command_code() {
	local _s="$_TEST_DIR/t1_exit7.sh"
	_write_script "t1_exit7.sh" "sh -c 'exit 7'"
	_run_dotfiles "$_s"
	_assert_rc 7
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |1| exit code 7 at ${_s}:2"
		_assert_stderr_contains "error stack |@| exit code 7"
	fi
}

test_nonzero_subshell_code() {
	local _s="$_TEST_DIR/t1_subshell.sh"
	_write_script "t1_subshell.sh" "(exit 7)
echo AFTER_SUBSHELL"
	_run_dotfiles "$_s"
	_assert_rc 7
	_assert_stdout_eq ""
	if [ "$_ACTIVE_BASH_MAJOR" -ge 4 ]; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |@| exit code 7"
	fi
}

# =============================================================================
# 2. Syntax errors
# =============================================================================

test_syntax_error_root() {
	local _s="$_TEST_DIR/t2_syn_root.sh"
	_write_script "t2_syn_root.sh" "if then fi"
	_run_dotfiles "$_s"
	_assert_rc 2
	_assert_stderr_contains "yntax error"
	_assert_no_launcher_frame
}

test_syntax_error_sourced_child() {
	local _c="$_TEST_DIR/t2_syn_child.sh"
	local _m="$_TEST_DIR/t2_syn_caller.sh"
	_write_script "t2_syn_child.sh" "if then fi"
	_write_script "t2_syn_caller.sh" "_source '$_c'
t2_syn_child"
	_run_dotfiles "$_m"
	_assert_rc 2
	_assert_stderr_contains "yntax error"
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |1| exit code 2 at ${_m}:3"
	fi
}

test_syntax_error_dot_sourced_helper() {
	local _h="$_TEST_DIR/t2_syn_helper.sh"
	local _m="$_TEST_DIR/t2_syn_dot_caller.sh"
	_write_raw_script "t2_syn_helper.sh" "if then fi"
	_write_script "t2_syn_dot_caller.sh" ". '$_h'
echo AFTER_DOT"
	_run_dotfiles "$_m"
	_assert_rc 2
	_assert_stdout_eq ""
	_assert_stderr_contains "yntax error"
	_assert_stderr_contains "t2_syn_helper.sh"
}

# =============================================================================
# 3. Unbound variables (set -u)
# =============================================================================

test_unbound_var_root() {
	local _s="$_TEST_DIR/t3_unbound_root.sh"
	_write_script "t3_unbound_root.sh" 'echo "$DOTFILES_TEST_UNBOUND_VAR"'
	_run_dotfiles "$_s"
	if _is_bash; then
		_assert_rc 1
		_assert_stderr_contains "unbound variable"
		if [ "$_ACTIVE_BASH_MAJOR" -ge 4 ]; then
			_assert_stderr_contains "[UNCAUGHT ERROR]"
		fi
	else
		_assert_rc_nonzero
		_assert_stderr_contains "not set"
	fi
}

test_unbound_var_sourced_child() {
	local _c="$_TEST_DIR/t3_unbound_child.sh"
	local _m="$_TEST_DIR/t3_unbound_caller.sh"
	_write_script "t3_unbound_child.sh" 'echo "$DOTFILES_TEST_UNBOUND_VAR"'
	_write_script "t3_unbound_caller.sh" "_source '$_c'
t3_unbound_child"
	_run_dotfiles "$_m"
	if _is_bash; then
		_assert_rc 1
		_assert_stderr_contains "unbound variable"
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	else
		_assert_rc_nonzero
		_assert_stderr_contains "not set"
	fi
}

# =============================================================================
# 4. _confirm & if interactions
# =============================================================================

test_confirm_bare_no_tty() {
	local _s="$_TEST_DIR/t4_confirm_bare.sh"
	_write_script "t4_confirm_bare.sh" '_confirm "Proceed?" "n"'
	_run_dotfiles_no_tty "$_s"
	if _is_bash; then
		_assert_rc 1
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |2| exit code 1 at $_REPO_ROOT/.src/lib/view/_confirm.sh:17"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_s}:2"
	else
		_assert_rc_nonzero
	fi
}

test_confirm_in_if_no_tty() {
	local _s="$_TEST_DIR/t4_confirm_if.sh"
	_write_script "t4_confirm_if.sh" 'if _confirm "Proceed?" "n"; then echo YES; else echo FALLBACK; fi'
	_run_dotfiles_no_tty "$_s"
	_assert_rc 0
	_assert_stdout_contains "FALLBACK"
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |2| exit code 1 at $_REPO_ROOT/.src/lib/view/_confirm.sh:17"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_s}:2"
	fi
}

test_confirm_in_if_then_later_crash() {
	local _s="$_TEST_DIR/t4_confirm_later.sh"
	_write_script "t4_confirm_later.sh" 'if _confirm "Proceed?" "n"; then :; fi
false'
	_run_dotfiles_no_tty "$_s"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 2
		_assert_stderr_contains "${_s}:2"
		_assert_stderr_contains "${_s}:3"
	fi
}

test_confirm_in_if_while_loop() {
	local _s="$_TEST_DIR/t4_confirm_loop.sh"
	_write_script "t4_confirm_loop.sh" '_i=0
while [ "$_i" -lt 2 ]; do
	if _confirm "Proceed?" "n"; then :; fi
	_i=$((_i + 1))
done'
	_run_dotfiles_no_tty "$_s"
	_assert_rc 0
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 2
	fi
}

test_intentional_exit_in_if() {
	local _c="$_TEST_DIR/t4_int_exit.sh"
	local _m="$_TEST_DIR/t4_int_if.sh"
	_write_script "t4_int_exit.sh" "exit 1"
	_write_script "t4_int_if.sh" "_source '$_c'
if t4_int_exit; then echo THEN; else echo ELSE; fi"
	_run_dotfiles "$_m"
	_assert_rc 0
	_assert_stdout_eq $'ELSE\n'
	_assert_stderr_empty
}

test_intentional_exit_bare() {
	local _c="$_TEST_DIR/t4_int_exit_bare_c.sh"
	local _m="$_TEST_DIR/t4_int_exit_bare.sh"
	_write_script "t4_int_exit_bare_c.sh" "exit 1"
	_write_script "t4_int_exit_bare.sh" "_source '$_c'
t4_int_exit_bare_c"
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_os_helpers_in_if() {
	local _s="$_TEST_DIR/t4_os_helpers.sh"
	_write_script "t4_os_helpers.sh" 'if _is_macos; then echo MAC; else echo NOT_MAC; fi
if _is_ubuntu; then echo UBU; else echo NOT_UBU; fi'
	_run_dotfiles "$_s"
	_assert_rc 0
	_assert_stderr_empty
}

test_confirm_pty_no() {
	local _s="$_TEST_DIR/t4_confirm_pty_n.sh"
	_write_script "t4_confirm_pty_n.sh" 'if _confirm "Proceed?" "n"; then echo RESULT=YES; else echo RESULT=NO; fi'
	_run_dotfiles_pty "$_s" "[y/N]" $'n\n'
	_assert_rc 0
	_assert_stdout_contains "RESULT=NO"
	_assert_stderr_empty
}

test_confirm_pty_yes() {
	local _s="$_TEST_DIR/t4_confirm_pty_y.sh"
	_write_script "t4_confirm_pty_y.sh" 'if _confirm "Proceed?" "n"; then echo RESULT=YES; else echo RESULT=NO; fi'
	_run_dotfiles_pty "$_s" "[y/N]" $'y\n'
	_assert_rc 0
	_assert_stdout_contains "RESULT=YES"
	_assert_stderr_empty
}

test_confirm_pty_default_enter() {
	local _s="$_TEST_DIR/t4_confirm_pty_def.sh"
	_write_script "t4_confirm_pty_def.sh" 'if _confirm "Proceed?" "y"; then echo RESULT=YES; else echo RESULT=NO; fi'
	_run_dotfiles_pty "$_s" "[Y/n]" $'\n'
	_assert_rc 0
	_assert_stdout_contains "RESULT=YES"
	_assert_stderr_empty
}

# =============================================================================
# 5. Nested calls, recursion, & dot-sourced helpers
# =============================================================================

test_dot_sourced_helper_error() {
	local _h="$_TEST_DIR/t5_helper.sh"
	local _m="$_TEST_DIR/t5_main.sh"
	_write_raw_script "t5_helper.sh" '_helper_fail() {
	false
}'
	_write_script "t5_main.sh" ". '$_h'
_helper_fail"
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |2| exit code 1 at ${_h}:"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_nested_source_chain_a_b_c() {
	local _c="$_TEST_DIR/t5_c.sh"
	local _b="$_TEST_DIR/t5_b.sh"
	local _a="$_TEST_DIR/t5_a.sh"
	_write_script "t5_c.sh" "false"
	_write_script "t5_b.sh" "_source '$_c'
t5_c"
	_write_script "t5_a.sh" "_source '$_b'
t5_b"
	_run_dotfiles "$_a"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |3| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |2| exit code 1 at ${_b}:3"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_a}:3"
	fi
}

test_recursive_source_script() {
	local _r="$_TEST_DIR/t5_rec_src.sh"
	local _m="$_TEST_DIR/t5_rec_src_main.sh"
	_write_script "t5_rec_src.sh" '_depth="$1"
if [ "$_depth" -gt 1 ]; then
	_source "'"$_r"'"
	t5_rec_src $((_depth - 1))
fi
false'
	_write_script "t5_rec_src_main.sh" "_source '$_r'
t5_rec_src 3"
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |4| exit code 1 at ${_r}:7"
		_assert_stderr_contains "error stack |3| exit code 1 at ${_r}:5"
		_assert_stderr_contains "error stack |2| exit code 1 at ${_r}:5"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
		_assert_stderr_contains "error stack |@| exit code 1"
	fi
}

test_recursive_dot_sourced_function() {
	local _h="$_TEST_DIR/t5_rec_fn.sh"
	local _m="$_TEST_DIR/t5_rec_fn_main.sh"
	_write_raw_script "t5_rec_fn.sh" '_rec_fn() {
	local _d="$1"
	if [ "$_d" -le 1 ]; then
		false
	fi
	_rec_fn $((_d - 1))
}'
	_write_script "t5_rec_fn_main.sh" ". '$_h'
_rec_fn 3"
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |4| exit code 1 at ${_h}:"
		_assert_stderr_contains "error stack |3| exit code 1 at ${_h}:"
		_assert_stderr_contains "error stack |2| exit code 1 at ${_h}:"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_helper_calling_source_bare() {
	local _c="$_TEST_DIR/t5_hc_child.sh"
	local _h="$_TEST_DIR/t5_hc_helper.sh"
	local _m="$_TEST_DIR/t5_hc_main.sh"
	_write_script "t5_hc_child.sh" "false"
	_write_raw_script "t5_hc_helper.sh" "_source '$_c'
_h_bare() {
	# line 3
	t5_hc_child
}"
	_write_script "t5_hc_main.sh" ". '$_h'
_h_bare"
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |3| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |2| exit code 1 at ${_h}:4"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_helper_calling_source_cmdsub() {
	local _c="$_TEST_DIR/t5_hcmd_child.sh"
	local _h="$_TEST_DIR/t5_hcmd_helper.sh"
	local _m="$_TEST_DIR/t5_hcmd_main.sh"
	_write_script "t5_hcmd_child.sh" "false"
	_write_raw_script "t5_hcmd_helper.sh" "_source '$_c'
_h_cmdsub() {
	local _v
	# line 4
	_v=\"\$(t5_hcmd_child)\"
}"
	_write_script "t5_hcmd_main.sh" ". '$_h'
_h_cmdsub"
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_count "error stack |" 4
		_assert_stderr_contains "error stack |3| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |2| exit code 1 at ${_h}:5"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_helper_if_source_then_fail() {
	local _c="$_TEST_DIR/t5_hif_child.sh"
	local _h="$_TEST_DIR/t5_hif_helper.sh"
	local _m="$_TEST_DIR/t5_hif_main.sh"
	_write_script "t5_hif_child.sh" "false"
	_write_raw_script "t5_hif_helper.sh" "_source '$_c'
_h_if_fail() {
	if t5_hif_child; then :; fi
	false
}"
	_write_script "t5_hif_main.sh" ". '$_h'
_h_if_fail"
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 2
	fi
}

test_non_root_catches_crash_flushed_by_root() {
	local _c="$_TEST_DIR/t5_flush_c.sh"
	local _b="$_TEST_DIR/t5_flush_b.sh"
	local _a="$_TEST_DIR/t5_flush_a.sh"
	_write_script "t5_flush_c.sh" "false"
	_write_script "t5_flush_b.sh" "_source '$_c'
if t5_flush_c; then :; fi
exit 0"
	_write_script "t5_flush_a.sh" "_source '$_b'
t5_flush_b"
	_run_dotfiles "$_a"
	_assert_rc 0
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |2| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_b}:3"
		_assert_stderr_contains "error stack |@| exit code 1"
	fi
}

# =============================================================================
# 6. Command substitutions & plain subprocesses
# =============================================================================

test_cmdsub_dotfiles_child() {
	local _c="$_TEST_DIR/t6_df_child.sh"
	local _m="$_TEST_DIR/t6_df_main.sh"
	_write_script "t6_df_child.sh" "false"
	_write_script "t6_df_main.sh" "_v=\"\$('$_c')\""
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_count "error stack |" 3
		_assert_stderr_contains "error stack |2| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:2"
	fi
}

test_cmdsub_plain_bash_child() {
	local _c="$_TEST_DIR/t6_bash_child.sh"
	local _m="$_TEST_DIR/t6_bash_main.sh"
	_write_raw_script "t6_bash_child.sh" "#!/usr/bin/env bash
false"
	_write_script "t6_bash_main.sh" "_v=\"\$('$_c')\""
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |2| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:2"
	fi
}

test_cmdsub_source_child() {
	local _c="$_TEST_DIR/t6_src_child.sh"
	local _m="$_TEST_DIR/t6_src_main.sh"
	_write_script "t6_src_child.sh" "false"
	_write_script "t6_src_main.sh" "_source '$_c'
_v=\"\$(t6_src_child)\""
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_count "error stack |" 3
		_assert_stderr_contains "error stack |2| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_nested_cmdsub() {
	local _c="$_TEST_DIR/t6_nested_c.sh"
	local _h="$_TEST_DIR/t6_nested_h.sh"
	local _m="$_TEST_DIR/t6_nested_m.sh"
	_write_script "t6_nested_c.sh" "false"
	_write_raw_script "t6_nested_h.sh" "_outer_fn() {
	local _w
	_w=\"\$('$_c')\"
}"
	_write_script "t6_nested_m.sh" ". '$_h'
_v=\"\$(_outer_fn)\""
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |3| exit code 1 at ${_c}:2"
		_assert_stderr_contains "error stack |2| exit code 1 at ${_h}:3"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_cmdsub_no_shebang_child() {
	local _c="$_TEST_DIR/t6_noshebang_child.sh"
	local _m="$_TEST_DIR/t6_noshebang_main.sh"
	_write_raw_script "t6_noshebang_child.sh" "# no shebang line at all
# line 2
err_noshebang_cmd_xyz"
	_write_script "t6_noshebang_main.sh" "_v=\"\$('$_c')\""
	_run_dotfiles "$_m"
	_assert_rc 127
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |2| exit code 127 at ${_c}:3"
		_assert_stderr_contains "error stack |1| exit code 127 at ${_m}:2"
	fi
}

# =============================================================================
# 7. _throw custom error messages
# =============================================================================

test_throw_root() {
	local _m="$_TEST_DIR/t7_throw_root.sh"
	_write_script "t7_throw_root.sh" '_throw 1 "Custom root boom"'
	_run_dotfiles "$_m"
	_assert_rc 1
	_assert_stderr_count "[ERROR]" 1
	_assert_stderr_contains "Custom root boom"
	_assert_stderr_not_contains "[UNCAUGHT ERROR]"
	if _is_bash; then
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:2"
	else
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:"
	fi
	_assert_stderr_contains "error stack |@| exit code 1"
}

test_throw_child() {
	local _c="$_TEST_DIR/t7_throw_child.sh"
	local _m="$_TEST_DIR/t7_throw_child_m.sh"
	_write_script "t7_throw_child.sh" '_throw 42 "Custom child boom"'
	_write_script "t7_throw_child_m.sh" "_source '$_c'
t7_throw_child"
	_run_dotfiles "$_m"
	_assert_rc 42
	_assert_stderr_count "[ERROR]" 1
	_assert_stderr_contains "Custom child boom"
	_assert_stderr_not_contains "[UNCAUGHT ERROR]"
	if _is_bash; then
		_assert_stderr_contains "error stack |2| exit code 42 at ${_c}:2"
		_assert_stderr_contains "error stack |1| exit code 42 at ${_m}:3"
	else
		_assert_stderr_contains "error stack |2| exit code 42 at ${_c}:"
		_assert_stderr_contains "error stack |1| exit code 42 at ${_m}:"
	fi
	_assert_stderr_contains "error stack |@| exit code 42"
}

test_throw_multiline() {
	local _m="$_TEST_DIR/t7_throw_multi.sh"
	_write_script "t7_throw_multi.sh" '_throw 5 "Line one
Line two"'
	_run_dotfiles "$_m"
	_assert_rc 5
	_assert_stderr_count "[ERROR]" 1
	_assert_stderr_contains "Line one"
	_assert_stderr_contains "Line two"
	_assert_stderr_contains "error stack |@| exit code 5"
}

test_throw_in_if_no_msg_leak() {
	local _c="$_TEST_DIR/t7_leak_c.sh"
	local _m="$_TEST_DIR/t7_leak_m.sh"
	_write_script "t7_leak_c.sh" '_throw 9 "Transient boom"'
	_write_script "t7_leak_m.sh" "_source '$_c'
if t7_leak_c; then :; fi
false"
	_run_dotfiles "$_m"
	_assert_rc 1
	_assert_stderr_count "[ERROR]" 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
	fi
	_assert_stderr_contains "Transient boom"
}

# =============================================================================
# 8. _export error safety, _run_loose, SIGINT/SIGHUP, _onexit, & temp cleanup
# =============================================================================

test_export_not_applied_on_crash() {
	local _c="$_TEST_DIR/t8_exp_fail_c.sh"
	local _m="$_TEST_DIR/t8_exp_fail_m.sh"
	_write_script "t8_exp_fail_c.sh" '_export "$1" "mutated"
false'
	_write_script "t8_exp_fail_m.sh" "_source '$_c'
_x='original'
if t8_exp_fail_c _x; then :; fi
printf '%s\n' \"\$_x\""
	_run_dotfiles "$_m"
	_assert_rc 0
	_assert_stdout_eq $'original\n'
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
	fi
}

test_export_nested_isolation() {
	local _in="$_TEST_DIR/t8_exp_in.sh"
	local _out="$_TEST_DIR/t8_exp_out.sh"
	local _m="$_TEST_DIR/t8_exp_m.sh"
	_write_script "t8_exp_in.sh" '_export "$1" "inner"'
	_write_script "t8_exp_out.sh" "_source '$_in'
_in_val=''
t8_exp_in _in_val
_export \"\$1\" \"outer:\$_in_val\""
	_write_script "t8_exp_m.sh" "_source '$_out'
_out_val=''
t8_exp_out _out_val
printf '%s\n' \"\$_out_val\""
	_run_dotfiles "$_m"
	_assert_rc 0
	_assert_stdout_eq $'outer:inner\n'
	_assert_stderr_empty
}

test_export_sets_variable_locally_and_in_caller() {
	local _c="$_TEST_DIR/t8_exp_local_c.sh"
	local _m="$_TEST_DIR/t8_exp_local_m.sh"
	_write_script "t8_exp_local_c.sh" '_export _name "local_and_parent"
printf "IN_CHILD=%s\n" "${_name:-unset}"'
	_write_script "t8_exp_local_m.sh" "_source '$_c'
t8_exp_local_c
printf 'IN_CALLER=%s\n' \"\${_name:-unset}\"
_export _root_var 'at_root'
printf 'AT_ROOT=%s\n' \"\${_root_var:-unset}\""
	_run_dotfiles "$_m"
	_assert_rc 0
	_assert_stdout_eq $'IN_CHILD=local_and_parent\nIN_CALLER=local_and_parent\nAT_ROOT=at_root\n'
	_assert_stderr_empty
}

test_export_survives_plain_child_and_propagates_to_source_child() {
	local _leaf="$_TEST_DIR/t8_exp_leaf.sh"
	local _plain="$_TEST_DIR/t8_exp_plain.sh"
	local _mid="$_TEST_DIR/t8_exp_mid.sh"
	local _root="$_TEST_DIR/t8_exp_root.sh"
	_write_script "t8_exp_leaf.sh" 'printf "IN_LEAF=%s\n" "${_res:-unset}"'
	_write_raw_script "t8_exp_plain.sh" '#!/usr/bin/env bash
_export _res "from_plain"
printf "IN_PLAIN=%s\n" "${_res:-unset}"'
	_write_script "t8_exp_mid.sh" "_source '$_leaf'
_export _res 'from_mid'
'$_plain'
printf 'MID_AFTER_PLAIN=%s\n' \"\${_res:-unset}\"
t8_exp_leaf"
	_write_script "t8_exp_root.sh" "_source '$_mid'
_res='initial'
t8_exp_mid
printf 'IN_ROOT=%s\n' \"\${_res:-unset}\""
	_run_dotfiles "$_root"
	_assert_rc 0
	_assert_stdout_eq $'IN_PLAIN=from_plain\nMID_AFTER_PLAIN=from_mid\nIN_LEAF=from_mid\nIN_ROOT=from_mid\n'
	_assert_stderr_empty
}

test_export_special_chars_and_invalid_name() {
	local _c="$_TEST_DIR/t8_exp_special_c.sh"
	local _m="$_TEST_DIR/t8_exp_special_m.sh"
	local _expected=$'line1 \x27single\x27 "double" $HOME \\back `tick`\nline2\n\n'
	_write_script "t8_exp_special_c.sh" '_val="$1"
_export _out "$_val"
_export _empty ""
[ "$_out" = "$_val" ] || exit 1
[ -n "${_empty+x}" ] && [ -z "$_empty" ] || exit 1
printf "CHILD_OK\n"'
	_write_script "t8_exp_special_m.sh" "_source '$_c'
_expected=\"\$1\"
t8_exp_special_c \"\$_expected\"
[ \"\$_out\" = \"\$_expected\" ] || exit 1
[ -n \"\${_empty+x}\" ] && [ -z \"\$_empty\" ] || exit 1
printf 'CALLER_OK\n'
if _export '1bad' 'x' 2>/dev/null; then
	echo 'BAD_NAME_ALLOWED'
else
	echo 'BAD_NAME_REJECTED'
fi
if _export 'a;echo pwn' 'x' 2>/dev/null; then
	echo 'INJ_ALLOWED'
else
	echo 'INJ_REJECTED'
fi"
	_run_dotfiles "$_m" "$_expected"
	_assert_rc 0
	_assert_stdout_eq $'CHILD_OK\nCALLER_OK\nBAD_NAME_REJECTED\nINJ_REJECTED\n'
	_assert_stderr_empty
}

test_run_loose_survives_errors() {
	local _c="$_TEST_DIR/t8_loose_c.sh"
	local _m="$_TEST_DIR/t8_loose_m.sh"
	_write_script "t8_loose_c.sh" 'false
echo "${UNDEF_LOOSE_VAR}" >/dev/null
echo "SURVIVED"'
	_write_script "t8_loose_m.sh" "_run_loose '$_c'"
	_run_dotfiles "$_m"
	_assert_rc 0
	_assert_stdout_contains "SURVIVED"
	_assert_stderr_empty
}

_run_signal_test() {
	local _sig="$1"
	local _tag="$2"
	local _s="$_TEST_DIR/t8_sig_${_tag}.sh"
	local _pid_f="$_TEST_DIR/t8_sig_${_tag}.pid"
	local _out_f="$_TEST_DIR/t8_sig_${_tag}.out"
	local _err_f="$_TEST_DIR/t8_sig_${_tag}.err"
	local _env_args=(
		-u _TRAP_ERROR_FILE
		-u _DOTFILES_ROOT_PID
		-u _DOTFILES_IS_ROOT_PROCESS
		-u BASH_ENV
		-u DOTFILES_ENV_FILE
		-u _DOTFILES_CALLER_VARS_FILE
		-u _DOTFILES_STRICT_MODE
		-u _DOTFILES_SHELL
	)
	[ -n "$_TEST_SHELL" ] && _env_args+=("_DOTFILES_SHELL=$_TEST_SHELL")
	_write_script "t8_sig_${_tag}.sh" '_oninterrupt() {
	echo "HOOK_RAN"
}
printf "%s" "$$" > "'"$_pid_f"'"
sleep 5'

	rm -f "$_pid_f"
	if command -v perl >/dev/null 2>&1; then
		env "${_env_args[@]}" \
			perl -MPOSIX=setsid -e '$SIG{INT}="DEFAULT"; $SIG{HUP}="DEFAULT"; setsid(); exec @ARGV' -- "$_DOTFILES_BIN" "$_s" >"$_out_f" 2>"$_err_f" </dev/null &
	else
		env "${_env_args[@]}" \
			python3 -c 'import os, signal, sys; signal.signal(signal.SIGINT, signal.SIG_DFL); signal.signal(signal.SIGHUP, signal.SIG_DFL); os.setsid(); os.execvp(sys.argv[1], sys.argv[1:])' "$_DOTFILES_BIN" "$_s" >"$_out_f" 2>"$_err_f" </dev/null &
	fi
	local _bg_pid=$!

	local _tries=0 _target_pid=""
	while [ "$_tries" -lt 40 ]; do
		if [ -s "$_pid_f" ]; then
			IFS='' read -r _target_pid < "$_pid_f" || true
			[ -n "$_target_pid" ] && break
		fi
		sleep 0.05 2>/dev/null || sleep 1
		_tries=$((_tries + 1))
	done

	if [ -z "$_target_pid" ]; then
		kill -KILL "-$_bg_pid" "$_bg_pid" 2>/dev/null || true
		wait "$_bg_pid" 2>/dev/null || true
		_add_err "Timed out waiting for background script pid file"
		return 0
	fi

	kill "-$_sig" "-$_bg_pid" 2>/dev/null || kill "-$_sig" "$_target_pid" 2>/dev/null || true
	_LAST_RC=0
	wait "$_bg_pid" || _LAST_RC=$?
	_LAST_OUT=""
	_LAST_ERR=""
	IFS='' read -r -d '' _LAST_OUT < "$_out_f" || true
	IFS='' read -r -d '' _LAST_ERR < "$_err_f" || true

	_assert_rc_nonzero
	_assert_stdout_contains "INTERRUPTED"
	_assert_stdout_contains "HOOK_RAN"
}

test_sigint_interruption_and_hook() {
	_run_signal_test INT sigint
}

test_sighup_interruption_and_hook() {
	_run_signal_test HUP sighup
}

test_onexit_hook() {
	local _ok="$_TEST_DIR/t8_onexit_ok.sh"
	local _fail="$_TEST_DIR/t8_onexit_fail.sh"
	_write_script "t8_onexit_ok.sh" '_onexit() {
	echo "ONEXIT_RAN:$1"
}
exit 0'
	_write_script "t8_onexit_fail.sh" '_onexit() {
	echo "ONEXIT_RAN:$1"
}
false'
	_run_dotfiles "$_ok"
	_assert_rc 0
	if ! _is_bash || [ "$_ACTIVE_BASH_MAJOR" -ge 4 ]; then
		_assert_stdout_contains "ONEXIT_RAN:0"
	fi
	_run_dotfiles "$_fail"
	_assert_rc 1
	if ! _is_bash || [ "$_ACTIVE_BASH_MAJOR" -ge 4 ]; then
		_assert_stdout_contains "ONEXIT_RAN:1"
	fi
}

test_no_tmp_leaks() {
	local _after
	_after="$(_count_tmp_runtime_files)"
	if [ "$_after" -ne "$_PRE_TMP_RUNTIME_COUNT" ]; then
		_add_err "temp runtime file count changed: before=$_PRE_TMP_RUNTIME_COUNT after=$_after"
	fi
}

# =============================================================================
# 9. Transparent caller-var forwarding & real library helpers end-to-end
# =============================================================================

test_caller_in_transparent_read() {
	local _c="$_TEST_DIR/t9_cin_child.sh"
	local _m="$_TEST_DIR/t9_cin_main.sh"
	local _expected=$'a\x27b "c" $HOME\nFAKE=1\n__DOTFILES_SET_SEP__\nline2\n\n'
	local _expected_out

	if _is_bash; then
		_expected_out="$(printf 'LEN=%d\nVAL=[%s]\nNUM=42\nEXP=already_exported\nARR=[one two|three\x27four]' "${#_expected}" "$_expected")"$'\n'
		_write_script "t9_cin_child.sh" 'printf "LEN=%d\nVAL=[%s]\nNUM=%d\nEXP=%s\nARR=[%s|%s]\n" "${#_val}" "$_val" "$_num" "$_u_exp" "${_arr[0]}" "${_arr[1]}"'
		_write_script "t9_cin_main.sh" "_source '$_c'
_val=\"\$1\"
declare -i _num=42
export _u_exp='already_exported'
_arr=(\"one two\" \"three'four\")
t9_cin_child"
	else
		_expected_out="$(printf 'LEN=%d\nVAL=[%s]\nNUM=42\nEXP=already_exported' "${#_expected}" "$_expected")"$'\n'
		_write_script "t9_cin_child.sh" 'printf "LEN=%d\nVAL=[%s]\nNUM=%d\nEXP=%s\n" "${#_val}" "$_val" "$_num" "$_u_exp"'
		_write_script "t9_cin_main.sh" "_source '$_c'
_val=\"\$1\"
_num=42
export _u_exp='already_exported'
t9_cin_child"
	fi
	_run_dotfiles "$_m" "$_expected"
	_assert_rc 0
	_assert_stdout_eq "$_expected_out"
	_assert_stderr_empty
}

test_caller_in_readonly_and_special_vars() {
	local _c="$_TEST_DIR/t9_cin_skip_c.sh"
	local _m="$_TEST_DIR/t9_cin_skip_m.sh"
	_write_script "t9_cin_skip_c.sh" '_ifs_ok="CHANGED"
_def_ifs="$(printf " \t\nx")"; _def_ifs="${_def_ifs%x}"
[ "$IFS" = "$_def_ifs" ] && _ifs_ok="DEFAULT"
printf "OK:%s:%s:%s:%s\n" "${_ro_var:-unset}" "${UID:-unset}" "${BASH_VERSION:+set}" "$_ifs_ok"'
	_write_script "t9_cin_skip_m.sh" "_source '$_c'
readonly _ro_var='locked'
IFS='
'
t9_cin_skip_c _ro_var UID BASH_VERSION"
	_run_dotfiles "$_m"
	_assert_rc 0
	_assert_stdout_contains "OK:locked:"
	if _is_bash; then
		_assert_stdout_contains ":set:DEFAULT"
	else
		_assert_stdout_contains ":DEFAULT"
	fi
	_assert_stderr_empty
}

test_caller_in_propagates_to_grandchild_and_isolates_mutations() {
	local _leaf="$_TEST_DIR/t9_cin_leaf.sh"
	local _mid="$_TEST_DIR/t9_cin_mid.sh"
	local _root="$_TEST_DIR/t9_cin_root.sh"
	_write_script "t9_cin_leaf.sh" 'printf "LEAF=%s\n" "${_shared:-unset}"
_shared="from_leaf"'
	_write_script "t9_cin_mid.sh" "_source '$_leaf'
printf 'MID=%s\n' \"\${_shared:-unset}\"
_shared='from_mid'
t9_cin_leaf"
	_write_script "t9_cin_root.sh" "_source '$_mid'
_shared='from_root'
t9_cin_mid
printf 'ROOT_AFTER=%s\n' \"\${_shared:-unset}\""
	_run_dotfiles "$_root"
	_assert_rc 0
	_assert_stdout_contains "MID=from_root"
	_assert_stdout_contains "LEAF=from_mid"
	_assert_stdout_contains "ROOT_AFTER=from_root"
	_assert_stderr_empty
}

test_prompt_and_confirm_pty_reads_caller_default() {
	local _s="$_TEST_DIR/t9_pac_default.sh"
	_write_script "t9_pac_default.sh" '_my_name="Arthur"
_prompt_and_confirm "Name:" _my_name
printf "RES=[%s]\n" "$_my_name"'
	_run_dotfiles_pty "$_s" "Name: (Arthur)" $'\n' "Confirm [y/N]" $'y\n'
	_assert_rc 0
	_assert_stdout_contains "RES=[Arthur]"
	_assert_stderr_empty
}

test_prompt_and_confirm_pty_override_and_retry() {
	local _s="$_TEST_DIR/t9_pac_retry.sh"
	_write_script "t9_pac_retry.sh" '_my_name="Old"
_prompt_and_confirm "Name:" _my_name
printf "RES=[%s]\n" "$_my_name"'
	_run_dotfiles_pty "$_s" \
		"Name: (Old)" $'Wrong\n' \
		"Confirm [y/N]" $'n\n' \
		"Name: (Old)" $'New Name\n' \
		"Confirm [y/N]" $'y\n'
	_assert_rc 0
	_assert_stdout_contains "RES=[New Name]"
	_assert_stderr_empty
}

test_create_string_var_e2e() {
	local _s="$_TEST_DIR/t9_csv_e2e.sh"
	local _expected=$'line 1 \x27single\x27 "double" $HOME\n\n\n'
	local _expected_out
	_expected_out="$(printf 'LEN=%d\nVAL=[%s]' "${#_expected}" "$_expected")"$'\n'

	_write_script "t9_csv_e2e.sh" '_out=""
_create_string_var _out <<-"EOF"
line 1 '\''single'\'' "double" $HOME


EOF
printf "LEN=%d\nVAL=[%s]\n" "${#_out}" "$_out"'
	_run_dotfiles "$_s"
	_assert_rc 0
	_assert_stdout_eq "$_expected_out"
	_assert_stderr_empty
}

test_select_alternative_e2e() {
	local _s="$_TEST_DIR/t9_sel_e2e.sh"
	_write_script "t9_sel_e2e.sh" '_choice=""
_select_alternative "Pick:" _choice "a" "Alpha" "b" "Beta"
printf "CHOICE=[%s]\n" "$_choice"'
	_run_dotfiles_pty "$_s" "2) Beta" $'2\n'
	_assert_rc 0
	_assert_stdout_contains "CHOICE=[b]"
	_assert_stderr_not_contains "[ERROR]"
	_assert_stderr_not_contains "[UNCAUGHT ERROR]"

	_run_dotfiles_pty "$_s" "2) Beta" $'9\n'
	_assert_rc 127
	_assert_stderr_count "[ERROR]" 1
	_assert_stderr_contains "Invalid selection"
}

test_files_link_unknown_program_e2e() {
	_run_dotfiles "$_REPO_ROOT/.src/files_link.sh" "nonexistent_program_xyz"
	_assert_rc 1
	_assert_stderr_count "[ERROR]" 1
	_assert_stderr_contains "Unknown program nonexistent_program_xyz"
	if ! _is_bash; then
		_assert_stderr_contains "error stack |1| exit code 1 at $_REPO_ROOT/.src/files_link.sh:"
	elif [ "$_ACTIVE_BASH_MAJOR" -ge 4 ]; then
		_assert_stderr_contains "error stack |1| exit code 1 at $_REPO_ROOT/.src/files_link.sh:50"
	else
		local _fl_last_line
		_fl_last_line="$(wc -l < "$_REPO_ROOT/.src/files_link.sh" | tr -d ' ')"
		_assert_stderr_contains "error stack |1| exit code 1 at $_REPO_ROOT/.src/files_link.sh:${_fl_last_line}"
	fi
}

test_style_cmdsub_e2e() {
	local _s="$_TEST_DIR/t9_style_ok.sh"
	_write_script "t9_style_ok.sh" '_styled="$(_style "hi" fg_red)"
printf "[%s]\n" "$_styled"'
	_run_dotfiles "$_s"
	_assert_rc 0
	_assert_stdout_contains "hi"
	_assert_stdout_contains $'\033['
	_assert_stderr_empty

	local _c="$_TEST_DIR/t9_style_boom_c.sh"
	local _m="$_TEST_DIR/t9_style_boom_m.sh"
	_write_script "t9_style_boom_c.sh" '_ok="$(_style "hi" fg_red)"
false'
	_write_script "t9_style_boom_m.sh" "_source '$_c'
_out=\"\$(t9_style_boom_c)\""
	_run_dotfiles "$_m"
	_assert_rc 1
	if _is_bash; then
		_assert_stderr_count "[UNCAUGHT ERROR]" 1
		_assert_stderr_contains "error stack |2| exit code 1 at ${_c}:3"
		_assert_stderr_contains "error stack |1| exit code 1 at ${_m}:3"
	fi
}

test_concurrent_source_pipeline() {
	local _a="$_TEST_DIR/t9_pipe_a.sh"
	local _b="$_TEST_DIR/t9_pipe_b.sh"
	local _m="$_TEST_DIR/t9_pipe_m.sh"
	_write_script "t9_pipe_a.sh" 'printf "A:%s\n" "$_tag"'
	_write_script "t9_pipe_b.sh" 'IFS="" read -r _line
printf "B:[%s]:%s\n" "$_tag" "$_line"'
	_write_script "t9_pipe_m.sh" "_source '$_a'
_source '$_b'
_tag='shared'
t9_pipe_a | t9_pipe_b"
	_run_dotfiles "$_m"
	_assert_rc 0
	_assert_stdout_eq $'B:[shared]:A:shared\n'
	_assert_stderr_empty
}

test_prompt_and_confirm_special_default_and_invalid_var() {
	local _s="$_TEST_DIR/t9_pac_special.sh"
	local _bad="$_TEST_DIR/t9_pac_bad.sh"
	local _body
	IFS='' read -r -d '' _body <<'SCRIPTEOF' || true
_my_val=$(cat <<'VALEOF'
$(printf '%s%s' INJECT _RAN) 'quoted'
VALEOF
)
_prompt_and_confirm "Val:" _my_val
printf "RES=[%s]\n" "$_my_val"
SCRIPTEOF
	_write_script "t9_pac_special.sh" "$_body"
	_run_dotfiles_pty "$_s" "Val:" $'\n' "Confirm [y/N]" $'y\n'
	_assert_rc 0
	_assert_stdout_contains "RES=[\$(printf '%s%s' INJECT _RAN) 'quoted']"
	if [[ "$_LAST_OUT" == *"INJECT_RAN"* ]]; then
		_add_err "expected default command substitution NOT to execute; stdout=[$_LAST_OUT]"
	fi
	_assert_stderr_empty

	_write_script "t9_pac_bad.sh" '_prompt_and_confirm "Name:" "1bad"'
	_run_dotfiles "$_bad"
	_assert_rc 1
	_assert_stderr_contains "[ERROR]"
	_assert_stderr_contains "Invalid variable name: 1bad"
}

test_create_string_var_empty_stdin() {
	local _s="$_TEST_DIR/t9_csv_empty.sh"
	_write_script "t9_csv_empty.sh" '_out="not_empty"
_create_string_var _out </dev/null
[ -n "${_out+x}" ] && [ -z "$_out" ] || exit 1
printf "LEN=%d\n" "${#_out}"'
	_run_dotfiles "$_s"
	_assert_rc 0
	_assert_stdout_eq $'LEN=0\n'
	_assert_stderr_empty
}

test_dotfiles_help_and_declarative_run_flag() {
	_run_dotfiles --help
	_assert_rc 0
	_assert_stdout_contains "Usage: dotfiles"
	_assert_stdout_contains "--run"
	_assert_stdout_contains "--help"
	_assert_stderr_empty

	_run_dotfiles "$_REPO_ROOT/programs/git/files_link.sh"
	_assert_rc 0
	_assert_stdout_contains "/.gitconfig"
	_assert_stderr_empty

	_run_dotfiles "$_REPO_ROOT/programs/git/files_link.sh" --help
	_assert_rc 0
	_assert_stdout_contains "--run"
	_assert_stdout_contains ".src/files_link.sh"
	_assert_stderr_empty

	local _fake_home="$_TEST_DIR/fake_home"
	mkdir -p "$_fake_home"
	_run_clean env HOME="$_fake_home" "$_DOTFILES_BIN" "$_REPO_ROOT/programs/git/files_link.sh" --run
	_assert_rc 0
	_assert_stdout_contains "Success linking"
	if [ ! -L "$_fake_home/.gitconfig" ]; then
		_add_err "expected symlink at $_fake_home/.gitconfig"
	else
		local _target
		_target="$(readlink "$_fake_home/.gitconfig")"
		if [ "$_target" != "$_REPO_ROOT/programs/git/files/.gitconfig" ]; then
			_add_err "expected symlink target $_REPO_ROOT/programs/git/files/.gitconfig, got $_target"
		fi
	fi
}

test_git_postinstall_includeif_e2e() {
	local _fake_home="$_TEST_DIR/fake_git_home"
	local _fake_repo="$_TEST_DIR/fake_git_repo"
	local _fake_prog="$_fake_repo/programs/git"
	local _saved_home="$HOME"
	local _saved_path="$PATH"
	local _saved_dotfiles_bin="$_DOTFILES_BIN"
	local _had_ssh_auth_sock=0 _saved_ssh_auth_sock=""
	if [ -n "${SSH_AUTH_SOCK+x}" ]; then
		_had_ssh_auth_sock=1
		_saved_ssh_auth_sock="$SSH_AUTH_SOCK"
	fi
	local _postinstall="$_fake_prog/postinstall.sh"
	local _fake_ssh_macos_bin="$_TEST_DIR/fake_ssh_macos_bin"
	local _ssh_add_log="$_TEST_DIR/ssh_add.log"
	mkdir -p "$_fake_home" "$_fake_prog/files" "$_fake_repo/programs/.dotfiles/files" "$_fake_ssh_macos_bin"
	printf '#!/bin/sh\necho Darwin\n' > "$_fake_ssh_macos_bin/uname"
	printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\n' "$_ssh_add_log" > "$_fake_ssh_macos_bin/ssh-add"
	chmod +x "$_fake_ssh_macos_bin/uname" "$_fake_ssh_macos_bin/ssh-add"
	cp -R "$_REPO_ROOT/.src" "$_fake_repo/.src"
	cp "$_REPO_ROOT/programs/.dotfiles/files/dotfiles" "$_fake_repo/programs/.dotfiles/files/dotfiles"
	cp "$_REPO_ROOT/programs/git/postinstall.sh" "$_fake_prog/postinstall.sh"
	cp "$_REPO_ROOT/programs/git/files_link.sh" "$_fake_prog/files_link.sh"
	cp "$_REPO_ROOT/programs/git/files/.gitconfig" "$_fake_prog/files/.gitconfig"
	chmod +x "$_fake_repo/programs/.dotfiles/files/dotfiles" "$_fake_prog/postinstall.sh" "$_fake_prog/files_link.sh"

	_DOTFILES_BIN="$_fake_repo/programs/.dotfiles/files/dotfiles"
	export HOME="$_fake_home"
	export PATH="$_fake_ssh_macos_bin:$_saved_path"

	# Run 1: personal (with SSH key generation, empty passphrase skips ssh-add)
	_run_dotfiles_pty "$_postinstall" \
		"Git env (" $'personal\n' "Confirm [y/N]" $'y\n' \
		"Your name:" $'Personal User\n' "Confirm [y/N]" $'y\n' \
		"Your email (" $'user@personal.example\n' "Confirm [y/N]" $'y\n' \
		"SSH key path: (~/.ssh/personal_ed25519)" $'\n' "Confirm [y/N]" $'y\n' \
		"Generate it now?" $'y\n' \
		"Enter passphrase" $'\n' \
		"Enter same passphrase" $'\n'
	_assert_rc 0
	_assert_stderr_empty
	_assert_stdout_contains "https://github.com/settings/ssh/new"
	if [ ! -f "$_fake_home/.ssh/personal_ed25519" ] || [ ! -f "$_fake_home/.ssh/personal_ed25519.pub" ]; then
		_add_err "expected generated SSH key pair at $_fake_home/.ssh/personal_ed25519"
	elif ! grep -q "user@personal.example" "$_fake_home/.ssh/personal_ed25519.pub"; then
		_add_err "expected public key comment to contain user@personal.example"
	fi
	if [ -f "$_ssh_add_log" ]; then
		_add_err "expected ssh-add NOT to be invoked for empty-passphrase key"
	fi

	# Run 2: work (with distinct SSH key, decline generation)
	_run_dotfiles_pty "$_postinstall" \
		"Git env (" $'work\n' "Confirm [y/N]" $'y\n' \
		"Your name:" $'Work User\n' "Confirm [y/N]" $'y\n' \
		"Your email (" $'user@work.example\n' "Confirm [y/N]" $'y\n' \
		"SSH key path: (~/.ssh/work_ed25519)" $'~/.ssh/work_custom_ed25519\n' "Confirm [y/N]" $'y\n' \
		"Generate it now?" $'n\n'
	_assert_rc 0
	_assert_stderr_empty
	if [ -e "$_fake_home/.ssh/work_custom_ed25519" ]; then
		_add_err "expected SSH key NOT to be generated at $_fake_home/.ssh/work_custom_ed25519"
	fi

	# Run 3: oss (accept default SSH key, decline generation)
	_run_dotfiles_pty "$_postinstall" \
		"Git env (" $'oss\n' "Confirm [y/N]" $'y\n' \
		"Your name:" $'OSS User\n' "Confirm [y/N]" $'y\n' \
		"Your email (" $'user@oss.example\n' "Confirm [y/N]" $'y\n' \
		"SSH key path: (~/.ssh/oss_ed25519)" $'\n' "Confirm [y/N]" $'y\n' \
		"Generate it now?" $'n\n'
	_assert_rc 0
	_assert_stderr_empty

	# Run 4: empty env name rejected (no default user)
	_run_dotfiles_pty "$_postinstall" \
		"Git env (" $'\n' "Confirm [y/N]" $'y\n'
	_assert_rc 1
	_assert_stderr_contains "[ERROR]"
	_assert_stderr_contains "Git env name cannot be empty"

	# Run 5: secured (passphrase on macOS invokes ssh-add --apple-use-keychain and adds ssh options)
	_run_dotfiles_pty "$_postinstall" \
		"Git env (" $'secured\n' "Confirm [y/N]" $'y\n' \
		"Your name:" $'Secured User\n' "Confirm [y/N]" $'y\n' \
		"Your email (" $'user@secured.example\n' "Confirm [y/N]" $'y\n' \
		"SSH key path: (~/.ssh/secured_ed25519)" $'\n' "Confirm [y/N]" $'y\n' \
		"Generate it now?" $'y\n' \
		"Enter passphrase" $'testpass123\n' \
		"Enter same passphrase" $'testpass123\n'
	_assert_rc 0
	_assert_stderr_empty
	if [ ! -f "$_ssh_add_log" ] || ! grep -qxF -- "--apple-use-keychain $_fake_home/.ssh/secured_ed25519" "$_ssh_add_log"; then
		_add_err "expected ssh-add --apple-use-keychain $_fake_home/.ssh/secured_ed25519 to be called"
	fi
	local _secured_ssh_cmd
	_secured_ssh_cmd="$(git config --file "$_fake_prog/files/secured/.gitconfig.private" core.sshCommand 2>/dev/null || true)"
	if [ "$_secured_ssh_cmd" != "ssh -i ~/.ssh/secured_ed25519 -o IdentitiesOnly=yes -o AddKeysToAgent=yes -o UseKeychain=yes" ]; then
		_add_err "unexpected secured core.sshCommand: [$_secured_ssh_cmd]"
	fi

	# Run 6: linux_sec (passphrase on Linux without SSH_AUTH_SOCK prints hint, skips ssh-add)
	local _fake_ssh_linux_bin="$_TEST_DIR/fake_ssh_linux_bin"
	local _ssh_add_linux_log="$_TEST_DIR/ssh_add_linux.log"
	mkdir -p "$_fake_ssh_linux_bin"
	printf '#!/bin/sh\necho Linux\n' > "$_fake_ssh_linux_bin/uname"
	printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\n' "$_ssh_add_linux_log" > "$_fake_ssh_linux_bin/ssh-add"
	chmod +x "$_fake_ssh_linux_bin/uname" "$_fake_ssh_linux_bin/ssh-add"
	export PATH="$_fake_ssh_linux_bin:$_saved_path"
	export SSH_AUTH_SOCK=""

	_run_dotfiles_pty "$_postinstall" \
		"Git env (" $'linux_sec\n' "Confirm [y/N]" $'y\n' \
		"Your name:" $'Linux User\n' "Confirm [y/N]" $'y\n' \
		"Your email (" $'user@linux.example\n' "Confirm [y/N]" $'y\n' \
		"SSH key path: (~/.ssh/linux_sec_ed25519)" $'\n' "Confirm [y/N]" $'y\n' \
		"Generate it now?" $'y\n' \
		"Enter passphrase" $'testpass123\n' \
		"Enter same passphrase" $'testpass123\n'
	_assert_rc 0
	_assert_stderr_empty
	if [ -f "$_ssh_add_linux_log" ]; then
		_add_err "expected ssh-add NOT to be invoked on Linux without SSH_AUTH_SOCK"
	fi
	_assert_stdout_contains 'eval "$(ssh-agent -s)" && ssh-add ~/.ssh/linux_sec_ed25519'
	local _linux_ssh_cmd
	_linux_ssh_cmd="$(git config --file "$_fake_prog/files/linux_sec/.gitconfig.private" core.sshCommand 2>/dev/null || true)"
	if [ "$_linux_ssh_cmd" != "ssh -i ~/.ssh/linux_sec_ed25519 -o IdentitiesOnly=yes" ]; then
		_add_err "unexpected linux_sec core.sshCommand: [$_linux_ssh_cmd]"
	fi

	export HOME="$_saved_home"
	export PATH="$_saved_path"
	if [ "$_had_ssh_auth_sock" -eq 1 ]; then
		export SSH_AUTH_SOCK="$_saved_ssh_auth_sock"
	else
		unset SSH_AUTH_SOCK
	fi
	_DOTFILES_BIN="$_saved_dotfiles_bin"

	# Verify raw preview of files_link.private.sh contains no .private
	_run_clean env HOME="$_fake_home" "$_DOTFILES_BIN" "$_fake_prog/files_link.private.sh"
	_assert_rc 0
	_assert_stdout_contains "$_fake_home/.gitconfig_envs"
	_assert_stdout_contains "personal/.gitconfig -> $_fake_home/workspace/personal/.gitconfig"
	_assert_stdout_contains "work/.gitconfig -> $_fake_home/workspace/work/.gitconfig"
	_assert_stdout_contains "oss/.gitconfig -> $_fake_home/workspace/oss/.gitconfig"
	if [[ "$_LAST_OUT" == *".private"* ]]; then
		_add_err "expected files_link.private.sh output not to contain .private; stdout=[$_LAST_OUT]"
	fi
	_assert_stderr_empty

	# Add domain-first and action-first dot-segment link scripts without .private in their name
	printf '#!/usr/bin/env dotfiles\n\necho "$HOME/.extra_secret"\n' > "$_fake_prog/extra.files_link.sh"
	chmod +x "$_fake_prog/extra.files_link.sh"
	printf 'secret\n' > "$_fake_prog/files/.extra_secret.private"
	printf '#!/usr/bin/env dotfiles\n\necho "$HOME/.extra_secret2"\n' > "$_fake_prog/files_link.extra2.sh"
	chmod +x "$_fake_prog/files_link.extra2.sh"
	printf 'secret2\n' > "$_fake_prog/files/.extra_secret2.private"

	# Link once, then again to verify idempotency
	_run_clean env HOME="$_fake_home" "$_DOTFILES_BIN" "$_REPO_ROOT/.src/files_link.sh" "$_fake_prog"
	_assert_rc 0
	_assert_stderr_empty

	local _check_link
	_check_link() {
		local _lp="$1" _exp="$2" _act
		if [ ! -L "$_lp" ]; then
			_add_err "expected symlink at $_lp"
			return
		fi
		_act="$(readlink "$_lp")"
		if [ "$_act" != "$_exp" ]; then
			_add_err "symlink $_lp expected target [$_exp], got [$_act]"
		fi
	}

	_check_link "$_fake_home/.gitconfig" "$_fake_prog/files/.gitconfig"
	_check_link "$_fake_home/.gitconfig_envs" "$_fake_prog/files/.gitconfig_envs.private"
	_check_link "$_fake_home/workspace/personal/.gitconfig" "$_fake_prog/files/personal/.gitconfig.private"
	_check_link "$_fake_home/workspace/work/.gitconfig" "$_fake_prog/files/work/.gitconfig.private"
	_check_link "$_fake_home/workspace/oss/.gitconfig" "$_fake_prog/files/oss/.gitconfig.private"
	_check_link "$_fake_home/.extra_secret" "$_fake_prog/files/.extra_secret.private"
	_check_link "$_fake_home/.extra_secret2" "$_fake_prog/files/.extra_secret2.private"

	_run_clean env HOME="$_fake_home" "$_DOTFILES_BIN" "$_REPO_ROOT/.src/files_link.sh" "$_fake_prog"
	_assert_rc 0
	_assert_stdout_contains "Already linked:"
	_assert_stderr_empty

	local _r0="$_fake_home/other/r0"
	local _r1="$_fake_home/workspace/personal/r1"
	local _r2="$_fake_home/workspace/work/r2"
	local _r3="$_fake_home/workspace/oss/r3"
	mkdir -p "$_r0" "$_r1" "$_r2" "$_r3"
	git -C "$_r0" init -q -b main
	git -C "$_r1" init -q -b main
	git -C "$_r2" init -q -b main
	git -C "$_r3" init -q -b main

	local _got
	_check_git_cfg() {
		local _repo="$1" _key="$2" _exp="$3"
		_got="$(env -u GIT_CONFIG_GLOBAL -u GIT_CONFIG_NOSYSTEM HOME="$_fake_home" git -C "$_repo" config "$_key" 2>/dev/null || true)"
		if [ "$_got" != "$_exp" ]; then
			_add_err "repo=$_repo key=$_key expected=[$_exp] got=[$_got]"
		fi
	}

	_check_git_cfg "$_r0" user.name ""
	_check_git_cfg "$_r0" user.email ""
	_check_git_cfg "$_r0" core.sshCommand ""

	_check_git_cfg "$_r1" user.name "Personal User"
	_check_git_cfg "$_r1" user.email "user@personal.example"
	_check_git_cfg "$_r1" core.sshCommand "ssh -i ~/.ssh/personal_ed25519 -o IdentitiesOnly=yes"

	_check_git_cfg "$_r2" user.name "Work User"
	_check_git_cfg "$_r2" user.email "user@work.example"
	_check_git_cfg "$_r2" core.sshCommand "ssh -i ~/.ssh/work_custom_ed25519 -o IdentitiesOnly=yes"

	_check_git_cfg "$_r3" user.name "OSS User"
	_check_git_cfg "$_r3" user.email "user@oss.example"
	_check_git_cfg "$_r3" core.sshCommand "ssh -i ~/.ssh/oss_ed25519 -o IdentitiesOnly=yes"
}

test_fresh_install_bootstrap_e2e() {
	local _fresh_path="" _old_ifs="$IFS" _p
	IFS=':'
	for _p in $PATH; do
		if [ -n "$_p" ] && [ ! -x "$_p/dotfiles" ]; then
			_fresh_path="${_fresh_path:+${_fresh_path}:}$_p"
		fi
	done
	IFS="$_old_ifs"

	# 1. .src/install.sh without dotfiles on PATH and missing program arg
	_run_clean env PATH="$_fresh_path" "$_REPO_ROOT/.src/install.sh"
	_assert_rc 1
	_assert_stderr_contains "[ERROR]"
	_assert_stderr_contains "Missing program name"

	# Build an isolated fixture git repo from the working tree
	local _fixture_repo="$_TEST_DIR/fixture_repo"
	local _fixture_git_home="$_TEST_DIR/fixture_git_home"
	mkdir -p "$_fixture_repo/programs/git/files" "$_fixture_git_home"
	cp "$_REPO_ROOT/install.sh" "$_fixture_repo/install.sh"
	chmod +x "$_fixture_repo/install.sh"
	cp -R "$_REPO_ROOT/.src" "$_fixture_repo/.src"
	cp -R "$_REPO_ROOT/programs/.dotfiles" "$_fixture_repo/programs/.dotfiles"
	cp "$_REPO_ROOT/programs/git/.terminal_env" "$_fixture_repo/programs/git/.terminal_env"
	cp "$_REPO_ROOT/programs/git/files_link.sh" "$_fixture_repo/programs/git/files_link.sh"
	cp "$_REPO_ROOT/programs/git/postinstall.sh" "$_fixture_repo/programs/git/postinstall.sh"
	cp "$_REPO_ROOT/programs/git/files/.gitconfig" "$_fixture_repo/programs/git/files/.gitconfig"
	cp -R "$_REPO_ROOT/shell" "$_fixture_repo/shell"

	env -u GIT_CONFIG_GLOBAL -u GIT_CONFIG_NOSYSTEM HOME="$_fixture_git_home" \
		git -C "$_fixture_repo" init -q -b master
	env -u GIT_CONFIG_GLOBAL -u GIT_CONFIG_NOSYSTEM HOME="$_fixture_git_home" \
		git -C "$_fixture_repo" add -A
	env -u GIT_CONFIG_GLOBAL -u GIT_CONFIG_NOSYSTEM HOME="$_fixture_git_home" \
		git -C "$_fixture_repo" -c user.name=Test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m fixture

	_run_piped_install_pty() {
		local _fake_home="$1" _override_dir="$2" _run_path="$3"
		shift 3
		local _out_f="$_TEST_DIR/_last.out"
		local _err_f="$_TEST_DIR/_last.err"
		_LAST_RC=0
		_LAST_OUT=""
		_LAST_ERR=""
		_LAST_RC="$(python3 - "$_ACTIVE_SHELL_BIN" "$_REPO_ROOT/install.sh" "$_out_f" "$_err_f" "$_fake_home" "$_run_path" "$_fixture_repo" "$_override_dir" "$_TEST_SHELL" "$@" <<-'PYEOF'
import fcntl, os, pty, select, subprocess, sys, termios, time

shell_bin, script_path, out_f, err_f, fake_home, fresh_path, fixture_repo, override_dir, test_shell = sys.argv[1:10]
args = sys.argv[10:]
pairs = [(args[i].encode(), args[i + 1].encode()) for i in range(0, len(args), 2)]

with open(script_path, "rb") as f:
    script_bytes = f.read()

env = os.environ.copy()
for k in (
    "_TRAP_ERROR_FILE",
    "_DOTFILES_ROOT_PID",
    "_DOTFILES_IS_ROOT_PROCESS",
    "BASH_ENV",
    "DOTFILES_ENV_FILE",
    "_DOTFILES_CALLER_VARS_FILE",
    "_DOTFILES_STRICT_MODE",
    "_DOTFILES_SHELL",
    "DOTFILES_DIR",
    "DOTFILES_REPO",
):
    env.pop(k, None)
env["HOME"] = fake_home
env["PATH"] = fresh_path
env["DOTFILES_REPO"] = fixture_repo
env["GIT_CONFIG_NOSYSTEM"] = "1"
env.pop("GIT_CONFIG_GLOBAL", None)
if override_dir:
    env["DOTFILES_DIR"] = override_dir
if test_shell:
    env["_DOTFILES_SHELL"] = test_shell

master, slave = pty.openpty()

def setup_ctty():
    os.setsid()
    fcntl.ioctl(slave, termios.TIOCSCTTY, 0)

p = subprocess.Popen(
    [shell_bin],
    stdin=subprocess.PIPE,
    stdout=slave,
    stderr=subprocess.PIPE,
    env=env,
    preexec_fn=setup_ctty,
    close_fds=True,
)
os.close(slave)

p.stdin.write(script_bytes)
p.stdin.close()

out_buf = b""
err_buf = b""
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
            while step < len(pairs):
                exp_b, send_b = pairs[step]
                idx = out_buf.find(exp_b, scan_pos)
                if idx == -1:
                    break
                os.write(master, send_b)
                scan_pos = idx + len(exp_b)
                step += 1
        else:
            err_buf += chunk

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
sys.stdout.write(str(rc))
PYEOF
)"
		IFS='' read -r -d '' _LAST_OUT < "$_out_f" || true
		IFS='' read -r -d '' _LAST_ERR < "$_err_f" || true
	}

	_assert_install_links() {
		local _home="$1" _repo_real="$2" _pair _lp _exp _act
		for _pair in \
			".dotfiles/bin/dotfiles:programs/.dotfiles/files/dotfiles" \
			".bash_profile:shell/bash/files/.bash_profile" \
			".bashrc:shell/bash/files/.bashrc" \
			".zprofile:shell/zsh/files/.zprofile" \
			".zshenv:shell/zsh/files/.zshenv" \
			".zshrc:shell/zsh/files/.zshrc"
		do
			_lp="$_home/${_pair%%:*}"
			_exp="$_repo_real/${_pair#*:}"
			if [ ! -L "$_lp" ]; then
				_add_err "expected symlink at $_lp"
				continue
			fi
			_act="$(readlink "$_lp")"
			if [ "$_act" != "$_exp" ]; then
				_add_err "symlink $_lp expected target [$_exp], got [$_act]"
			fi
		done
	}

	# 2. Default path accepted with Enter, decline git setup
	local _home_def="$_TEST_DIR/fake_home_default"
	mkdir -p "$_home_def"
	_run_piped_install_pty "$_home_def" "" "$_fresh_path" \
		"Edit path? [y/N]" $'\n' \
		"Set up git profile now?" $'\n'
	_assert_rc 0
	_assert_stderr_not_contains "[ERROR]"
	_assert_stderr_not_contains "[UNCAUGHT ERROR]"
	_assert_stderr_not_contains "No such file or directory"
	local _def_repo="$_home_def/workspace/artdiniz/dotfiles"
	if [ ! -f "$_def_repo/programs/.dotfiles/install.sh" ]; then
		_add_err "expected cloned install.sh at $_def_repo/programs/.dotfiles/install.sh"
	else
		local _def_repo_real
		_def_repo_real="$(CDPATH='' cd -P "$_def_repo" && pwd)"
		if [ ! -L "$_home_def/.dotfiles/src" ]; then
			_add_err "expected symlink at $_home_def/.dotfiles/src"
		elif [ "$(readlink "$_home_def/.dotfiles/src")" != "$_def_repo_real" ]; then
			_add_err "expected $_home_def/.dotfiles/src -> $_def_repo_real, got $(readlink "$_home_def/.dotfiles/src")"
		fi
		_assert_install_links "$_home_def" "$_def_repo_real"
	fi

	# 3. Edit path via 'y' -> ~/.dotfiles/src, accept git setup + SSH key gen (verifies self-deletion guard)
	local _home_edit="$_TEST_DIR/fake_home_edit"
	mkdir -p "$_home_edit"
	_run_piped_install_pty "$_home_edit" "" "$_fresh_path" \
		"Edit path? [y/N]" $'y\n' \
		"Dotfiles directory (" $'~/.dotfiles/src\n' \
		"Edit path? [y/N]" $'\n' \
		"Set up git profile now?" $'y\n' \
		"Git env (" $'personal\n' \
		"Confirm [y/N]" $'y\n' \
		"Your name:" $'Personal User\n' \
		"Confirm [y/N]" $'y\n' \
		"Your email (" $'user@personal.example\n' \
		"Confirm [y/N]" $'y\n' \
		"SSH key path: (~/.ssh/personal_ed25519)" $'\n' \
		"Confirm [y/N]" $'y\n' \
		"Generate it now?" $'y\n' \
		"Enter passphrase" $'\n' \
		"Enter same passphrase" $'\n'
	_assert_rc 0
	_assert_stderr_not_contains "[ERROR]"
	_assert_stderr_not_contains "[UNCAUGHT ERROR]"
	_assert_stderr_not_contains "No such file or directory"
	local _edit_repo="$_home_edit/.dotfiles/src"
	if [ ! -d "$_edit_repo" ] || [ -L "$_edit_repo" ]; then
		_add_err "expected real directory at $_edit_repo"
	elif [ ! -f "$_edit_repo/programs/.dotfiles/install.sh" ]; then
		_add_err "expected install.sh preserved at $_edit_repo/programs/.dotfiles/install.sh"
	else
		local _edit_repo_real
		_edit_repo_real="$(CDPATH='' cd -P "$_edit_repo" && pwd)"
		_assert_install_links "$_home_edit" "$_edit_repo_real"
		if [ ! -f "$_home_edit/.ssh/personal_ed25519" ] || [ ! -f "$_home_edit/.ssh/personal_ed25519.pub" ]; then
			_add_err "expected generated SSH key pair at $_home_edit/.ssh/personal_ed25519"
		fi
		local _gpair _glp _gexp _gact
		for _gpair in \
			".gitconfig:programs/git/files/.gitconfig" \
			".gitconfig_envs:programs/git/files/.gitconfig_envs.private" \
			"workspace/personal/.gitconfig:programs/git/files/personal/.gitconfig.private"
		do
			_glp="$_home_edit/${_gpair%%:*}"
			_gexp="$_edit_repo_real/${_gpair#*:}"
			if [ ! -L "$_glp" ]; then
				_add_err "expected symlink at $_glp"
				continue
			fi
			_gact="$(readlink "$_glp")"
			if [ "$_gact" != "$_gexp" ]; then
				_add_err "symlink $_glp expected target [$_gexp], got [$_gact]"
			fi
		done
	fi

	# 4. Existing non-dotfiles directory rejected
	local _home_conflict="$_TEST_DIR/fake_home_conflict"
	mkdir -p "$_home_conflict/existing_dir"
	_run_piped_install_pty "$_home_conflict" "$_home_conflict/existing_dir" "$_fresh_path" \
		"Edit path? [y/N]" $'\n'
	_assert_rc 1
	_assert_stderr_contains "already exists and is not a dotfiles repo"

	# 5. Missing git triggers macOS Xcode CLT prompt and fails cleanly on Linux
	local _real_git
	_real_git="$(command -v git)"
	local _clt_flag="$_TEST_DIR/clt_installed"
	local _fake_bin_macos="$_TEST_DIR/fake_bin_macos"
	mkdir -p "$_fake_bin_macos"
	printf '#!/bin/sh\necho Darwin\n' > "$_fake_bin_macos/uname"
	printf '#!/bin/sh\nif [ "${1:-}" = "-p" ]; then [ -f "%s" ]; exit $?; fi\nif [ "${1:-}" = "--install" ]; then touch "%s"; exit 0; fi\nexit 1\n' "$_clt_flag" "$_clt_flag" > "$_fake_bin_macos/xcode-select"
	printf '#!/bin/sh\nif [ -f "%s" ]; then exec "%s" "$@"; fi\nexit 1\n' "$_clt_flag" "$_real_git" > "$_fake_bin_macos/git"
	chmod +x "$_fake_bin_macos/uname" "$_fake_bin_macos/xcode-select" "$_fake_bin_macos/git"

	local _home_clt="$_TEST_DIR/fake_home_clt"
	mkdir -p "$_home_clt"
	_run_piped_install_pty "$_home_clt" "" "$_fake_bin_macos:$_fresh_path" \
		"Edit path? [y/N]" $'\n' \
		"Finish installing Xcode Command Line Tools" $'\n' \
		"Set up git profile now?" $'\n'
	_assert_rc 0
	if [ ! -f "$_clt_flag" ]; then
		_add_err "expected xcode-select --install to be invoked on Darwin when git is missing"
	fi
	if [ ! -f "$_home_clt/workspace/artdiniz/dotfiles/programs/.dotfiles/install.sh" ]; then
		_add_err "expected cloned install.sh at $_home_clt/workspace/artdiniz/dotfiles/programs/.dotfiles/install.sh"
	fi

	local _fake_bin_linux="$_TEST_DIR/fake_bin_linux"
	mkdir -p "$_fake_bin_linux"
	printf '#!/bin/sh\necho Linux\n' > "$_fake_bin_linux/uname"
	printf '#!/bin/sh\nexit 1\n' > "$_fake_bin_linux/git"
	chmod +x "$_fake_bin_linux/uname" "$_fake_bin_linux/git"

	local _home_nogit="$_TEST_DIR/fake_home_nogit"
	mkdir -p "$_home_nogit"
	_run_piped_install_pty "$_home_nogit" "" "$_fake_bin_linux:$_fresh_path" \
		"Edit path? [y/N]" $'\n'
	_assert_rc 1
	_assert_stderr_contains "Error: git is required."
}

test_action_script_discovery_and_runners_e2e() {
	local _fake_repo="$_TEST_DIR/fake_action_repo"
	local _prog="$_fake_repo/programs/demo"
	local _empty_prog="$_fake_repo/programs/empty"
	local _bin_darwin="$_TEST_DIR/fake_uname_darwin"
	local _bin_linux="$_TEST_DIR/fake_uname_linux"
	local _copy_home="$_TEST_DIR/copy_home"
	mkdir -p "$_prog/files" "$_empty_prog" "$_fake_repo/programs/.dotfiles/files" "$_bin_darwin" "$_bin_linux" "$_copy_home"
	cp -R "$_REPO_ROOT/.src" "$_fake_repo/.src"
	cp "$_REPO_ROOT/programs/.dotfiles/files/dotfiles" "$_fake_repo/programs/.dotfiles/files/dotfiles"
	chmod +x "$_fake_repo/programs/.dotfiles/files/dotfiles"

	printf '#!/bin/sh\necho Darwin\n' > "$_bin_darwin/uname"
	printf '#!/bin/sh\necho Linux\n' > "$_bin_linux/uname"
	chmod +x "$_bin_darwin/uname" "$_bin_linux/uname"

	local _f
	for _f in \
		postinstall.sh \
		postinstall.vmnet-sync.sh \
		extensions.postinstall.sh \
		postinstall.macos.sh \
		postinstall.ubuntu.sh \
		postinstall_legacy.sh \
		postinstall.md \
		postinstalled.sh \
		files_link.md
	do
		printf '#!/usr/bin/env dotfiles\n\necho "%s"\n' "$_f" > "$_prog/$_f"
		chmod +x "$_prog/$_f"
	done

	local _saved_path="$PATH"
	local _saved_bin="$_DOTFILES_BIN"
	local _probe="$_TEST_DIR/t9_fas_probe.sh"
	cat > "$_probe" <<EOF
#!/usr/bin/env dotfiles
_find_action_scripts "$_prog" "\$1" "\${2:-sh}"
EOF
	chmod +x "$_probe"

	export PATH="$_bin_darwin:$_saved_path"
	_run_dotfiles "$_probe" postinstall
	_assert_rc 0
	_assert_stderr_empty
	local _out_darwin="$_LAST_OUT"
	local _exp
	for _exp in postinstall.sh postinstall.vmnet-sync.sh extensions.postinstall.sh postinstall.macos.sh; do
		if [[ "$_out_darwin" != *"$_prog/$_exp"* ]]; then
			_add_err "Darwin: expected $_exp in output: [$_out_darwin]"
		fi
	done
	for _exp in postinstall.ubuntu.sh postinstall_legacy.sh postinstall.md postinstalled.sh; do
		if [[ "$_out_darwin" == *"$_prog/$_exp"* ]]; then
			_add_err "Darwin: did NOT expect $_exp in output: [$_out_darwin]"
		fi
	done

	export PATH="$_bin_linux:$_saved_path"
	_run_dotfiles "$_probe" postinstall
	_assert_rc 0
	_assert_stderr_empty
	local _out_linux="$_LAST_OUT"
	for _exp in postinstall.sh postinstall.vmnet-sync.sh extensions.postinstall.sh; do
		if [[ "$_out_linux" != *"$_prog/$_exp"* ]]; then
			_add_err "Linux: expected $_exp in output: [$_out_linux]"
		fi
	done
	if [[ "$_out_linux" == *"$_prog/postinstall.macos.sh"* ]]; then
		_add_err "Linux: did NOT expect postinstall.macos.sh in output: [$_out_linux]"
	fi

	export PATH="$_bin_darwin:$_saved_path"
	_run_dotfiles "$_probe" postinstall md
	_assert_rc 0
	_assert_stderr_empty
	_assert_stdout_eq "$_prog/postinstall.md"$'\n'

	export PATH="$_saved_path"

	# .src/uninstall.sh and .src/about.sh runners (empty throws, populated runs)
	_run_clean "$_fake_repo/.src/uninstall.sh" empty
	_assert_rc 1
	_assert_stderr_contains "No uninstall script found"

	_run_clean "$_fake_repo/.src/about.sh" empty
	_assert_rc 1
	_assert_stderr_contains "No about script found"

	_run_clean "$_fake_repo/.src/about.sh" "$_empty_prog"
	_assert_rc 1
	_assert_stderr_contains "No about script found"

	printf '#!/usr/bin/env dotfiles\n\necho "UNINSTALL_OK"\n' > "$_prog/uninstall.demo.sh"
	printf '#!/usr/bin/env dotfiles\n\necho "ABOUT_OK"\n' > "$_prog/about.sh"
	chmod +x "$_prog/uninstall.demo.sh" "$_prog/about.sh"

	_DOTFILES_BIN="$_fake_repo/programs/.dotfiles/files/dotfiles"
	local _uninstall_wrapper="$_TEST_DIR/t9_uninstall_wrapper.sh"
	printf '#!/usr/bin/env dotfiles\n"%s/.src/uninstall.sh" demo\n' "$_fake_repo" > "$_uninstall_wrapper"
	chmod +x "$_uninstall_wrapper"
	_run_dotfiles_pty "$_uninstall_wrapper" \
		"CONTINUE" $'1\n' \
		"CONTINUE" $'2\n'
	_assert_rc 0
	_assert_stdout_contains "UNINSTALL_OK"

	local _about_wrapper="$_TEST_DIR/t9_about_wrapper.sh"
	printf '#!/usr/bin/env dotfiles\n"%s/.src/about.sh" demo\n' "$_fake_repo" > "$_about_wrapper"
	chmod +x "$_about_wrapper"
	_run_dotfiles_pty "$_about_wrapper" \
		"CONTINUE" $'1\n' \
		"CONTINUE" $'2\n'
	_assert_rc 0
	_assert_stdout_contains "ABOUT_OK"

	# Multi-file files_copy and files_modify discovery
	printf 'one\n' > "$_prog/files/a.txt"
	printf 'two\n' > "$_prog/files/b.txt"
	printf '#!/usr/bin/env dotfiles\n\necho "%s/a.txt"\n' "$_copy_home" > "$_prog/files_copy.sh"
	printf '#!/usr/bin/env dotfiles\n\necho "%s/b.txt"\n' "$_copy_home" > "$_prog/files_copy.extra.sh"
	chmod +x "$_prog/files_copy.sh" "$_prog/files_copy.extra.sh"

	_run_clean env HOME="$_copy_home" "$_DOTFILES_BIN" "$_fake_repo/.src/files_copy.sh" "$_prog"
	_assert_rc 0
	if [ ! -f "$_copy_home/a.txt" ] || [ ! -f "$_copy_home/b.txt" ]; then
		_add_err "expected both a.txt and b.txt to be copied by multi-file files_copy"
	fi

	printf '{"k":1}\n' > "$_copy_home/target.json"
	printf '2\n' > "$_prog/files/target.json.k"
	printf '#!/usr/bin/env dotfiles\n\necho "%s/target.json"\n' "$_copy_home" > "$_prog/extra.files_modify.sh"
	chmod +x "$_prog/extra.files_modify.sh"

	local _mod_wrapper="$_TEST_DIR/t9_mod_wrapper.sh"
	printf '#!/usr/bin/env dotfiles\n"%s/.src/files_modify.sh" "%s"\n' "$_fake_repo" "$_prog" > "$_mod_wrapper"
	chmod +x "$_mod_wrapper"
	local _saved_home="$HOME"
	export HOME="$_copy_home"
	_run_dotfiles_pty "$_mod_wrapper" \
		"Back it up and overwrite it?" $'y\n'
	export HOME="$_saved_home"
	_assert_rc 0
	_assert_stderr_contains "Success modifying: target.json"
	if ! grep -q '"k"[[:space:]]*:[[:space:]]*2' "$_copy_home/target.json"; then
		_add_err "expected target.json to contain updated k=2, got [$(cat "$_copy_home/target.json")]"
	fi

	# .md files are NOT treated as declarative runner scripts by dotfiles launcher
	_run_clean "$_DOTFILES_BIN" "$_prog/files_link.md" --help
	_assert_rc 0
	if [[ "$_LAST_OUT" == *"--run"* ]]; then
		_add_err "expected files_link.md NOT to be dispatched as declarative script; stdout=[$_LAST_OUT]"
	fi

	_DOTFILES_BIN="$_saved_bin"
}

test_shell_env_source_matching_e2e() {
	local _fake_home="$_TEST_DIR/fake_shell_env_home"
	local _src="$_fake_home/.dotfiles/src"
	local _prog_hidden="$_src/programs/.hidden"
	local _prog_demo="$_src/programs/demo"
	local _bin_darwin="$_TEST_DIR/fake_env_uname_darwin"
	mkdir -p "$_prog_hidden" "$_prog_demo" "$_src/.src" "$_bin_darwin"
	cp -R "$_REPO_ROOT/.src/shell_env" "$_src/.src/shell_env"
	printf '#!/bin/sh\necho Darwin\n' > "$_bin_darwin/uname"
	chmod +x "$_bin_darwin/uname"

	printf 'printf "hidden_shell\\n" >> "$SE_LOG"\n' > "$_prog_hidden/.shell_env"
	printf 'printf "hidden_term\\n" >> "$SE_LOG"\n' > "$_prog_hidden/.terminal_env"

	local _f
	for _f in \
		.shell_env \
		.shell_env.private \
		.shell_env.bash \
		.shell_env.zsh \
		.shell_env.fish \
		.shell_env.macos.extra \
		.shell_env.ubuntu.extra \
		.shell_env_legacy \
		alias.terminal_env \
		ps1.terminal_env.bash \
		ps1.terminal_env.zsh \
		.terminal_env.zsh.extra \
		.terminal_env.extra
	do
		printf 'printf "%s\\n" >> "$SE_LOG"\n' "$_f" > "$_prog_demo/$_f"
	done

	local _sh_name _sh_bin _log _exp
	for _sh_name in bash zsh; do
		_sh_bin="$(command -v "$_sh_name" 2>/dev/null || true)"
		[ -n "$_sh_bin" ] || continue
		_log="$_TEST_DIR/shell_env_${_sh_name}.log"
		: > "$_log"
		_run_clean env HOME="$_fake_home" DOTFILES_HOME="$_fake_home/.dotfiles" SE_LOG="$_log" PATH="$_bin_darwin:$PATH" \
			"$_sh_bin" -c '_dotfiles_shell_name="$1"; . "$DOTFILES_HOME/src/.src/shell_env/.programs_shell_env_setup"; . "$DOTFILES_HOME/src/.src/shell_env/.programs_terminal_env_setup"' _ "$_sh_name"
		_assert_rc 0
		_assert_stderr_empty
		for _exp in hidden_shell hidden_term .shell_env .shell_env.private ".shell_env.$_sh_name" .shell_env.macos.extra alias.terminal_env "ps1.terminal_env.$_sh_name" .terminal_env.extra; do
			if ! grep -qxF "$_exp" "$_log"; then
				_add_err "$_sh_name: expected $_exp to be sourced; got [$(cat "$_log")]"
			fi
		done
		if [ "$_sh_name" = "zsh" ] && ! grep -qxF ".terminal_env.zsh.extra" "$_log"; then
			_add_err "zsh: expected .terminal_env.zsh.extra to be sourced; got [$(cat "$_log")]"
		fi
		if [ "$_sh_name" = "bash" ] && grep -qxF ".terminal_env.zsh.extra" "$_log"; then
			_add_err "bash: did NOT expect .terminal_env.zsh.extra to be sourced"
		fi
		local _other="zsh"
		[ "$_sh_name" = "zsh" ] && _other="bash"
		for _exp in ".shell_env.$_other" .shell_env.fish .shell_env.ubuntu.extra .shell_env_legacy "ps1.terminal_env.$_other"; do
			if grep -qxF "$_exp" "$_log"; then
				_add_err "$_sh_name: did NOT expect $_exp to be sourced; got [$(cat "$_log")]"
			fi
		done
	done
}

printf 'Running error-handling test suite (shell=%s bash_major=%s bin=%s)\n\n' "$_ACTIVE_SHELL_KIND" "$_ACTIVE_BASH_MAJOR" "$_ACTIVE_SHELL_BIN"

_run_test "1.1 top-level false" test_top_level_false
_run_test "1.2 command not found" test_command_not_found
_run_test "1.3 pipefail" test_pipefail
_run_test "1.4 non-zero command exit code (exit 7)" test_nonzero_command_code
_run_test "1.5 non-zero subshell exit code aborts execution" test_nonzero_subshell_code

_run_test "2.1 syntax error in root" test_syntax_error_root
_run_test "2.2 syntax error in _source child" test_syntax_error_sourced_child
_run_test "2.3 syntax error in dot-sourced helper" test_syntax_error_dot_sourced_helper

_run_test "3.1 unbound variable in root" test_unbound_var_root
_run_test "3.2 unbound variable in _source child" test_unbound_var_sourced_child

_run_test "4.1 bare _confirm without tty" test_confirm_bare_no_tty
_run_test "4.2 _confirm inside if without tty" test_confirm_in_if_no_tty
_run_test "4.3 _confirm inside if followed by later crash" test_confirm_in_if_then_later_crash
_run_test "4.4 _confirm inside if within while loop" test_confirm_in_if_while_loop
_run_test "4.5 intentional exit inside if" test_intentional_exit_in_if
_run_test "4.6 intentional exit bare" test_intentional_exit_bare
_run_test "4.7 _is_macos and _is_ubuntu inside if" test_os_helpers_in_if
_run_test "4.8 _confirm interactive PTY answering 'n'" test_confirm_pty_no
_run_test "4.9 _confirm interactive PTY answering 'y'" test_confirm_pty_yes
_run_test "4.10 _confirm interactive PTY default Enter" test_confirm_pty_default_enter

_run_test "5.1 dot-sourced helper error" test_dot_sourced_helper_error
_run_test "5.2 nested A -> _source B -> _source C" test_nested_source_chain_a_b_c
_run_test "5.3 recursive _source script" test_recursive_source_script
_run_test "5.4 recursive dot-sourced function" test_recursive_dot_sourced_function
_run_test "5.5 dot-sourced helper calling bare _source child" test_helper_calling_source_bare
_run_test "5.6 dot-sourced helper calling _source in \$()" test_helper_calling_source_cmdsub
_run_test "5.7 dot-sourced helper with if _source then fail" test_helper_if_source_then_fail
_run_test "5.8 non-root catches crash flushed by root" test_non_root_catches_crash_flushed_by_root

_run_test "6.1 command substitution with dotfiles child" test_cmdsub_dotfiles_child
_run_test "6.2 command substitution with plain bash child" test_cmdsub_plain_bash_child
_run_test "6.3 command substitution with _source child" test_cmdsub_source_child
_run_test "6.4 nested command substitution" test_nested_cmdsub
_run_test "6.5 command substitution with shebang-less child" test_cmdsub_no_shebang_child

_run_test "7.1 _throw in root" test_throw_root
_run_test "7.2 _throw in child" test_throw_child
_run_test "7.3 _throw multiline message" test_throw_multiline
_run_test "7.4 _throw inside if does not leak message" test_throw_in_if_no_msg_leak

_run_test "8.1 _export not applied when child crashes" test_export_not_applied_on_crash
_run_test "8.2 _export nested isolation" test_export_nested_isolation
_run_test "8.3 _export sets variable locally and in caller" test_export_sets_variable_locally_and_in_caller
_run_test "8.4 _export survives plain child and propagates to _source child" test_export_survives_plain_child_and_propagates_to_source_child
_run_test "8.5 _export preserves special chars and rejects invalid names" test_export_special_chars_and_invalid_name
_run_test "8.6 _run_loose survives errors" test_run_loose_survives_errors
_run_test "8.7 SIGINT interruption banner and _oninterrupt hook" test_sigint_interruption_and_hook
_run_test "8.8 SIGHUP interruption banner and _oninterrupt hook" test_sighup_interruption_and_hook
_run_test "8.9 _onexit hook on clean and error exit" test_onexit_hook

_run_test "9.1 transparent caller env forwarding without arguments" test_caller_in_transparent_read
_run_test "9.2 caller-in forwarding handles readonly user vars and protects IFS/specials" test_caller_in_readonly_and_special_vars
_run_test "9.3 caller-in propagates down nested _source chain with mutation isolation" test_caller_in_propagates_to_grandchild_and_isolates_mutations
_run_test "9.4 _prompt_and_confirm PTY reads caller default without \$3" test_prompt_and_confirm_pty_reads_caller_default
_run_test "9.5 _prompt_and_confirm PTY override and retry loop" test_prompt_and_confirm_pty_override_and_retry
_run_test "9.6 _create_string_var e2e preserves quotes and trailing newlines" test_create_string_var_e2e
_run_test "9.7 _select_alternative e2e valid choice and invalid throw" test_select_alternative_e2e
_run_test "9.8 files_link.sh e2e _throw on unknown program" test_files_link_unknown_program_e2e
_run_test "9.9 _style inside command substitution e2e" test_style_cmdsub_e2e
_run_test "9.10 concurrent _source helpers in a pipeline" test_concurrent_source_pipeline
_run_test "9.11 _prompt_and_confirm special default and invalid var name" test_prompt_and_confirm_special_default_and_invalid_var
_run_test "9.12 _create_string_var handles empty stdin" test_create_string_var_empty_stdin
_run_test "9.13 dotfiles --help and declarative --run dispatch" test_dotfiles_help_and_declarative_run_flag
_run_test "9.14 programs/git/postinstall.sh source-of-truth & files_link e2e" test_git_postinstall_includeif_e2e
_run_test "9.15 fresh install bootstrap & root install.sh PTY e2e" test_fresh_install_bootstrap_e2e
_run_test "9.16 action script discovery, OS filtering, and runners e2e" test_action_script_discovery_and_runners_e2e
_run_test "9.17 shell_env & terminal_env dot-token matching (bash/zsh)" test_shell_env_source_matching_e2e

_run_test "10.1 no leaked temp runtime files" test_no_tmp_leaks

printf '\nSummary: %d passed, %d failed\n' "$_PASS_COUNT" "$_FAIL_COUNT"
[ "$_FAIL_COUNT" -eq 0 ]
