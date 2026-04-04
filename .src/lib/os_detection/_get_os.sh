#!/usr/bin/env dotfiles
for os in macos ubuntu ubuntu_desktop; do
  _is_$os; [[ $? == ${1:-0} ]] && echo $os
done
