#!/usr/bin/env dotfiles

_path="$1"
_path_dirname="$(dirname "$_path")"
_path_filename="$(basename "$_path")"

_pretty_path_dirname="$(cd "$_path_dirname"; _pwd="$(pwd)"; printf "${_pwd/#$HOME/~}")"

printf "$_pretty_path_dirname/$_path_filename"
