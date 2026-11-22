if [ "$(tty)" = "/dev/tty0" ]; then
    clear
    printf '\n\n'
    cat /etc/banner.txt
    printf '\n'
    PS1='   esp32s31# '
    # Panel clear: restore the login screen (banner + fresh prompt)
    # WITHOUT blanking the whole screen first. The old version used
    # `command clear`, which wipes everything (banner included) and
    # leaves a blank screen if the banner redraw fails.
    # This version only erases the current input line, then redraws
    # the banner and lets the shell print a fresh prompt.
    clear() {
        printf '\r\033[K'
        cat /etc/banner.txt
        printf '\n'
    }
fi
