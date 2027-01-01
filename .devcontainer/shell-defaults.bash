# Interactive conveniences; scripts retain the normal ls behavior.
case $- in
  *i*) alias ls='ls --color=auto'; alias ll='ls -alF' ;;
esac
