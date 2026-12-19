#!/usr/bin/env dotfiles

grep "$@" || test $? = 1
