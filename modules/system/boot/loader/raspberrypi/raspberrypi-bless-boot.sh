# boot.loader.raspberry-pi.bootCounting: systemd's Automatic Boot Assessment
# with the Raspberry Pi firmware's tryboot, the counterpart of
# systemd-bless-boot.
#
#   status  print the state of the current boot: good, bad, indeterminate or
#           clean (not part of an assessment)
#   good    bless the current boot: config.txt boots this generation from now on
#   bad     mark the indeterminate generation bad, so it is not booted again
#
# Used by raspberrypi-tryboot.service:
#   boot      on a normal boot after a tryboot reboot, mark the generation bad
#   shutdown  before a tryboot reboot, record which generation it boots
#
# Set above by the module: firmware and gens_dir.

state=/var/lib/raspberrypi-bless-boot
gcroot=/nix/var/nix/gcroots/raspberrypi-bless-boot

log() { printf 'raspberrypi-bless-boot: %s\n' "$*" >&2; }
fail() {
  log "$*"
  exit 1
}
prefix_of() { sed -n "s@^os_prefix=$gens_dir/\\([A-Za-z0-9._-]*\\)/\$@\\1@p" "$1" | head -n 1; }
system_of() {
  local link=$firmware/$gens_dir/$1/system-link
  [[ -f $link ]] && readlink -f "$(<"$link")"
}
tryboot_flag() {
  local flag=/proc/device-tree/chosen/bootloader/tryboot
  [[ -r $flag && $(od -An -tx1 "$flag" | tr -d ' \n') == 00000001 ]]
}

booted=$(readlink -f /run/booted-system)
good_system=
[[ ! -f $firmware/config.txt ]] || good_system=$(system_of "$(prefix_of "$firmware/config.txt")") || true
indeterminate_system=
if [[ -f $firmware/tryboot.txt ]]; then
  indeterminate_system=$(system_of "$(prefix_of "$firmware/tryboot.txt")") || true
fi

boot_state() {
  if [[ $booted == "$good_system" ]]; then
    echo good
  elif [[ -e $state/bad/${booted##*/} ]]; then
    echo bad
  elif [[ -n $indeterminate_system && $booted == "$indeterminate_system" ]]; then
    echo indeterminate
  else
    echo clean
  fi
}

lock() {
  mkdir -p /run/lock
  exec 9>/run/lock/raspberrypi-bless-boot.lock
  flock 9
}

mark_bad() {
  local system=$1
  mkdir -p "$state/bad"
  touch "$state/bad/${system##*/}"
  if [[ $system == "$indeterminate_system" ]]; then
    rm -f -- "$firmware/tryboot.txt"
    sync -f "$firmware"
    if grep -qs tryboot /run/systemd/reboot-param; then
      rm -f -- /run/systemd/reboot-param
    fi
  fi
  rm -f -- "$state/attempted"
  log "marked $system bad"
}

case ${1:-status} in
  status)
    boot_state
    ;;

  good)
    lock
    case $(boot_state) in
      good | clean)
        log "nothing to bless: the current boot is $(boot_state)"
        exit 0
        ;;
      bad) fail 'the current boot is marked bad' ;;
    esac
    tryboot_flag || fail 'the current boot did not come from tryboot'
    systemctl is-active --quiet boot-complete.target || fail 'boot-complete.target has not been reached'
    cp -- "$firmware/config.txt" "$firmware/config.before-bless.txt"
    cp -- "$firmware/tryboot.txt" "$firmware/config.txt.new"
    sync -f "$firmware"
    mv -T -- "$firmware/config.txt.new" "$firmware/config.txt"
    rm -f -- "$firmware/tryboot.txt"
    sync -f "$firmware"
    ln -sfn -- "$booted" "$gcroot"
    rm -f -- "$state/attempted"
    log "blessed $booted"
    ;;

  bad)
    lock
    [[ -n $indeterminate_system ]] || fail 'there is no indeterminate generation'
    mark_bad "$indeterminate_system"
    ;;

  boot)
    [[ -f $state/attempted ]] || exit 0
    attempted=$(<"$state/attempted")
    [[ $attempted != "$booted" ]] || exit 0
    lock
    log "the tryboot reboot into $attempted did not stay up; this is the good generation"
    mark_bad "$attempted"
    ;;

  shutdown)
    grep -qs tryboot /run/systemd/reboot-param || exit 0
    [[ -n $indeterminate_system ]] || exit 0
    mkdir -p "$state"
    printf '%s\n' "$indeterminate_system" >"$state/attempted"
    sync "$state/attempted"
    ;;

  *)
    printf 'usage: raspberrypi-bless-boot {status|good|bad}\n' >&2
    exit 1
    ;;
esac
