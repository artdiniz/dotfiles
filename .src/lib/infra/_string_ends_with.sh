#!/usr/bin/env dotfiles
string="$1"
substring="$2"
if [ "${string%"$substring"}" != "$string" ]; then
    exit 0    # $substring is in $string
else
    exit 1    # $substring is not in $string
fi
