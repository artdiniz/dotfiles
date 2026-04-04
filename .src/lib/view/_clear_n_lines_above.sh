#!/usr/bin/env dotfiles
_n_lines="$1"
printf '\e[0A\e[0K'
i=0; while [ $i -lt $_n_lines ]; do
    printf '\e[1A\e[0K'
    i=$(( i + 1 ))
done
