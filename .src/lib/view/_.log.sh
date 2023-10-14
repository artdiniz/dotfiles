function _.log {
    "$@" 1>&2
}

function _dotfiles_session_.log {
    "$@" 1>&2 > "$DOTFILES_HOME/session.log" 
}