#! @bash@/bin/sh -e

# shellcheck disable=SC3030,SC3043,SC3044,SC3054

shopt -s nullglob

export PATH=/empty:@path@

usage() {
    echo "usage: $0 -c <path-to-configuration> [-d <firmware-dir>] [-n] [-s copy|warn|refuse]" >&2
    exit 1
}

generationPath=         # Path to nixos configuration/generation
target=/boot/firmware   # Firmware target directory
keepConfigTxt=          # -n: leave config.txt alone (boot assessment)
# What to do with boot code that differs from the one installed: copy it, or
# leave it and warn or refuse (boot assessment: every generation shares it).
sharedFirmware=copy

while getopts "c:d:ns:" opt; do
    case "$opt" in
        c) generationPath="$OPTARG" ;;
        d) target="$OPTARG" ;;
        n) keepConfigTxt=1 ;;
        s) sharedFirmware="$OPTARG" ;;
        \?) usage ;;
    esac
done

case "$sharedFirmware" in
    copy|warn|refuse) ;;
    *) usage ;;
esac

# With -s warn|refuse: report boot code that would change.
sharedChanged() {
    local what="$1"
    if [ "$sharedFirmware" = refuse ]; then
        echo "error: $what differs from the installed one; every generation shares it, so it cannot be assessed with tryboot" >&2
        exit 1
    fi
    echo "warning: $what differs from the installed one; leaving it unchanged"
}

# Copy a file from the Nix store to $target.
declare -A filesCopied

copyForced() {
    local src="$1"
    local dst="$2"

    local dstTmp="$dst.tmp.$$"

    cp "$src" "$dstTmp"
    mv "$dstTmp" "$dst"
}

# Add the firmware files
# fwdir=@firmware@/share/raspberrypi/boot/
SRC_FIRMWARE_DIR=@firmware@/share/raspberrypi/boot

echo "copying raspberry pi firmware..."

# Boot code

STARTFILES=("$SRC_FIRMWARE_DIR"/start*.elf)
BOOTCODE="$SRC_FIRMWARE_DIR/bootcode.bin"
FIXUPS=("$SRC_FIRMWARE_DIR"/fixup*.dat)
for SRC in "${STARTFILES[@]}" "$BOOTCODE" "${FIXUPS[@]}"; do
    dst="$target/$(basename "$SRC")"
    filesCopied[$dst]=1
    if [ "$sharedFirmware" != copy ]; then
        cmp -s "$SRC" "$dst" || sharedChanged "$(basename "$SRC")"
        continue
    fi
    copyForced "$SRC" "$dst"
done

# remove obsolete firmware files
for fn in $target/start*.elf $target/fixup*.dat; do
    if ! test "${filesCopied[$fn]}" = 1; then
        if [ "$sharedFirmware" != copy ]; then
            sharedChanged "$(basename "$fn") (obsolete)"
            continue
        fi
        rm -vf -- "$fn"
    fi
done

if [ -z "$keepConfigTxt" ]; then
    echo "copying config.txt..."
    # Add the config.txt
    copyForced @configTxt@ "$target/config.txt"
fi

echo "raspberry pi firmware installed"
