if [ "$(tty)" = "/dev/tty0" ]; then
    clear
    printf '\n\n'
    cat /etc/banner.txt
    printf '\n'
    PS1='   esp32s31# '
fi
