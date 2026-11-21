if [ "$(tty)" = "/dev/tty0" ]; then
    clear
    printf '\n\n'
    cat /etc/banner.txt
    printf '\n'
    PS1='   esp32s31# '
    # clear on the panel restores the login screen (banner + fresh
    # prompt) instead of leaving a blank screen with no cursor.
    # Only the interactive tty0 shell gets this; scripts and SSH
    # keep the normal clear.
    clear() {
        command clear
        cat /etc/banner.txt
        printf '\n'
    }
fi
