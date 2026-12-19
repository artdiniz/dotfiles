#!/usr/bin/env dotfiles
_n_lines="$1"
printf '\033[0A\033[0K'
i=0
while [ "$i" -lt "$_n_lines" ]; do
	printf '\033[1A\033[0K'
	i=$(( i + 1 ))
done
