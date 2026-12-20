#!/bin/sh
set -eu

_SELF_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
_REPO_ROOT="$(CDPATH='' cd -- "$_SELF_DIR/.." && pwd)"
_ENV_DIR="$_REPO_ROOT/.test_env"
_SRC_DIR="$_ENV_DIR/src"
_BIN_DIR="$_ENV_DIR/bin"

_BASH_VERSION="5.2.37"
_BASH_URL="https://ftp.gnu.org/gnu/bash/bash-${_BASH_VERSION}.tar.gz"
_DASH_VERSION="0.5.12"
_DASH_URL="http://gondor.apana.org.au/~herbert/dash/files/dash-${_DASH_VERSION}.tar.gz"

_force=0
while [ "$#" -gt 0 ]; do
	case "$1" in
		--force) _force=1 ;;
		*)
			printf 'Usage: %s [--force]\n' "$0" >&2
			exit 2
			;;
	esac
	shift
done

if [ "$_force" -eq 0 ] && [ -x "$_BIN_DIR/bash" ] && [ -x "$_BIN_DIR/dash" ]; then
	exit 0
fi

for _tool in curl tar make cc; do
	if ! command -v "$_tool" >/dev/null 2>&1; then
		printf 'test_setup.sh: required tool not found: %s\n' "$_tool" >&2
		exit 127
	fi
done

_jobs="$(sysctl -n hw.ncpu 2>/dev/null || nproc 2>/dev/null || echo 1)"
mkdir -p "$_SRC_DIR" "$_BIN_DIR"

if [ ! -x "$_BIN_DIR/bash" ] || [ "$_force" -eq 1 ]; then
	printf 'Building GNU Bash %s into %s ...\n' "$_BASH_VERSION" "$_BIN_DIR/bash"
	_bash_tar="$_SRC_DIR/bash-${_BASH_VERSION}.tar.gz"
	_bash_src="$_SRC_DIR/bash-${_BASH_VERSION}"
	rm -rf "$_bash_src" "$_bash_tar"
	curl -fsSL "$_BASH_URL" -o "$_bash_tar"
	tar -xzf "$_bash_tar" -C "$_SRC_DIR"
	(
		cd "$_bash_src"
		CFLAGS="-O2 -Wno-implicit-function-declaration" \
			./configure --prefix="$_ENV_DIR" --without-bash-malloc --disable-nls
		make -j"$_jobs"
		make install
	)
fi

if [ ! -x "$_BIN_DIR/dash" ] || [ "$_force" -eq 1 ]; then
	printf 'Building Dash %s into %s ...\n' "$_DASH_VERSION" "$_BIN_DIR/dash"
	_dash_tar="$_SRC_DIR/dash-${_DASH_VERSION}.tar.gz"
	_dash_src="$_SRC_DIR/dash-${_DASH_VERSION}"
	rm -rf "$_dash_src" "$_dash_tar"
	curl -fsSL "$_DASH_URL" -o "$_dash_tar"
	tar -xzf "$_dash_tar" -C "$_SRC_DIR"
	(
		cd "$_dash_src"
		CFLAGS="-O2" ./configure --prefix="$_ENV_DIR"
		make -j"$_jobs"
		make install
	)
fi

rm -rf "$_SRC_DIR" "${_ENV_DIR:?}/share" "${_ENV_DIR:?}/include" "${_ENV_DIR:?}/lib"

printf '\nLocal test shells ready in %s:\n' "$_BIN_DIR"
printf '  bash: %s (%s)\n' "$_BIN_DIR/bash" "$("$_BIN_DIR/bash" --version | head -n 1)"
printf '  dash: %s\n' "$_BIN_DIR/dash"
