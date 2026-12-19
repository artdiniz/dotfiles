#!/usr/bin/env dotfiles
# https://stackoverflow.com/questions/2829613/how-do-you-tell-if-a-string-contains-another-string-in-posix-sh

string="$1"
substring="$2"
if [ "${string#*"$substring"}" != "$string" ]; then
    exit 0    # $substring is in $string
else
    exit 1    # $substring is not in $string
fi
