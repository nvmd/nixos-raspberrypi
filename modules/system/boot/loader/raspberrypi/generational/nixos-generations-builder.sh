#! @bash@/bin/sh -e

# shellcheck disable=SC3043,SC3044,SC3054

shopt -s nullglob

export PATH=/empty:@path@

# used to track copied generations to decide which are obsolete
# and need to be removed
declare -A activeGenerations

moveWBackup() {
    local src="$1"
    local dst="$2"

    # Backup $dst if already exists
    local dstBkp="$dst.bkp.$$"
    if [ -e "$dst" ]; then
        mv "$dst" "$dstBkp"
    fi

    # Move $src as "new" $dst
    mv "$src" "$dst"

    # Remove backup directory of the previous $dst
    rm -rf "$dstBkp"
}

# Copy generation's kernel, initrd, cmdline to `gensDir/generationName`.
addEntry() {
    local generationPath="$1"
    local generationName="$2"
    local gensDir="$3"

    local dst="$gensDir/$generationName"

    echo "* nixos generation '$generationName' -> $dst"
    # Don't copy the files if $dst already exists, unless it's the default
    # configuration.
    # This means that we have to create $dst atomically to prevent partially
    # copied generations if this script is ever interrupted.
    #
    # For "default" generation: make backup and then replace with the new
    # "default", minimizing the time when where isn't any "default" generation
    # directory
    if ! [ -e $dst ] || [ "$generationName" = "default" ]; then
        local dstTmp="$dst.tmp.$$"
        mkdir -p "$dstTmp" || true

        @nixosGenBuilder@ -c "$generationPath" -n "$generationName" -d "$dstTmp"

        # Move new generation on its place, backing up the previous version
        # if it exists
        # This may only happen when "$generationName" = "default"
        moveWBackup "$dstTmp" "$dst"
    fi

    activeGenerations["$generationName"]=1
}

# The generation folder an `os_prefix=<gensDir>/<name>/` line in $1 points at.
prefixOf() {
    sed -n 's@^os_prefix=@nixosGenerationsDir@/\([A-Za-z0-9._-]*\)/$@\1@p' "$1" | head -n 1
}

removeObsoleteGenerations() {
    local path="$1"

    echo "removing obsolete generations in $path..."
    for gen in $path/*; do
        if ! [ "${activeGenerations["$(basename "$gen")"]}" = 1 ]; then
            echo "* $gen is obsolete"
            rm -vrf "$gen"
        fi
    done
}

addAllEntries() {
    local defaultGenerationPath="$1"
    local outdir="$2"
    local numGenerations="$3"

    local gensDir="$outdir/@nixosGenerationsDir@"
    mkdir -p "$gensDir" || true

    if [ -n "$assess" ]; then
        # Boot assessment: the folder config.txt boots (the good generation)
        # is never rewritten or removed, and `default` is not updated.
        activeGenerations["$goodName"]=1
    else
        # Add default generation
        addEntry "$defaultGenerationPath" default "$gensDir"
    fi

    if [ "$numGenerations" -gt 0 ]; then
        # Add up to $numGenerations generations of the system profile, in reverse
        # (most recent to least recent) order.
        for generation in $(
            (cd /nix/var/nix/profiles && ls -d system-*-link) \
            | sed 's/system-\([0-9]\+\)-link/\1/' \
            | sort -n -r \
            | head -n "$numGenerations"); do
            link=/nix/var/nix/profiles/system-$generation-link
            addEntry "$link" "${generation}-default" "$gensDir"
            for specialisation in $(
                ls /nix/var/nix/profiles/system-$generation-link/specialisation \
                | sort -n -r); do
                link=/nix/var/nix/profiles/system-$generation-link/specialisation/$specialisation
                addEntry "$link" "${generation}-${specialisation}" "$gensDir"
            done
        done
    fi

    if [ -n "$assess" ] && [ "$defaultGenerationPath" != "$goodSystem" ]; then
        # The generation to assess, also when it is not in the system profile
        # or older than the newest $numGenerations.
        addEntry "$defaultGenerationPath" "$assessName" "$gensDir"
    fi

    removeObsoleteGenerations "$gensDir"
}

# Name of the folder for the generation $1: `<N>-default` for the newest
# profile generation that is $1, otherwise its store path hash.
generationName() {
    local system="$1"
    local link
    for link in $(
        (cd /nix/var/nix/profiles && ls -d system-*-link) \
        | sed 's/system-\([0-9]\+\)-link/\1/' \
        | sort -n -r); do
        if [ "$(readlink -f "/nix/var/nix/profiles/system-$link-link")" = "$system" ]; then
            echo "$link-default"
            return
        fi
    done
    basename "$system" | cut -c 1-32
}

# Boot assessment (`-a`): install $default as indeterminate. tryboot.txt
# points at its folder and the next reboot boots it once, through the
# firmware's tryboot; config.txt is left alone. raspberrypi-bless-boot makes
# it the default by copying tryboot.txt to config.txt.
installTryboot() {
    local tryboot="$fwtarget/tryboot.txt"
    if [ "$default" = "$goodSystem" ]; then
        echo "$default is the good generation; nothing to assess"
        rm -f "$tryboot" "$tryboot.tmp.$$"
        if grep -qs tryboot /run/systemd/reboot-param; then
            rm -f /run/systemd/reboot-param
        fi
        return
    fi

    sed "s@^os_prefix=.*@os_prefix=@nixosGenerationsDir@/$assessName/@" @configTxt@ > "$tryboot.tmp.$$"
    sync "$tryboot.tmp.$$"
    mv "$tryboot.tmp.$$" "$tryboot"
    sync "$fwtarget"

    # Installing a generation again assesses it again.
    rm -f "/var/lib/raspberrypi-bless-boot/bad/$(basename "$default")"
    # `systemctl reboot` passes this to reboot(2); the firmware driver then
    # sets the tryboot flag.
    if [ -d /run/systemd ]; then
        echo "0 tryboot" > /run/systemd/reboot-param
    fi
    echo "installed $default as indeterminate (@nixosGenerationsDir@/$assessName); the next reboot boots it once"
}

usage() {
    echo "usage: $0 -c <path-to-default-configuration> [-b <boot-dir>] [-g <num-generations>]" >&2
    exit 1
}


default=                # Default configuration
numGenerations=0        # Number of other generations to keep (kernel, initrd, DTBs, overlays)
assess=                 # Install as indeterminate with tryboot (boot assessment)
sharedFirmware=warn     # With -a: warn or refuse when boot code would change

echo "$0: $@"
while getopts "c:b:g:f:as:" opt; do
    case "$opt" in
        c) default="$OPTARG" ;;
        b) boottarget="$OPTARG" ;;
        g) numGenerations="$OPTARG" ;;
        f) fwtarget="$OPTARG" ;;
        a) assess=1 ;;
        s) sharedFirmware="$OPTARG" ;;
        \?) usage ;;
    esac
done

if [ -z "$boottarget" ] && [ -z "$fwtarget" ]; then
    echo "Error: at least one of \`-b <boot-dir>\` and \`-f <firmware-dir>\` must be set"
    usage
fi

if [ -n "$fwtarget" ] && [ -n "$assess" ]; then
    default=$(readlink -f "$default")
    goodName=
    if [ -f "$fwtarget/config.txt" ]; then
        goodName=$(prefixOf "$fwtarget/config.txt")
        if [ -z "$goodName" ] || ! [ -d "$fwtarget/@nixosGenerationsDir@/$goodName" ]; then
            echo "error: config.txt does not boot a generation under @nixosGenerationsDir@/" >&2
            exit 1
        fi
    fi
fi

if [ -n "$fwtarget" ] && [ -n "$assess" ] && [ -n "$goodName" ]; then
    # Serialise with raspberrypi-bless-boot.
    if [ -d /run/lock ]; then
        exec 9>/run/lock/raspberrypi-bless-boot.lock
        flock 9
    fi
    goodSystem=$(cat "$fwtarget/@nixosGenerationsDir@/$goodName/system-link")
    assessName=$(generationName "$default")
    if [ "$default" != "$goodSystem" ] && [ "$assessName" = "$goodName" ]; then
        assessName=$(basename "$default" | cut -c 1-32)
    fi
    echo "checking nixos-generation-independent firmware..."
    @installFirmwareBuilder@ -c "$default" -d "$fwtarget" -n -s "$sharedFirmware"

    # A folder of that name may hold another system (a store hash name
    # reused, or a profile rolled back): replace it.
    if [ -e "$fwtarget/@nixosGenerationsDir@/$assessName/system-link" ] \
        && [ "$(cat "$fwtarget/@nixosGenerationsDir@/$assessName/system-link")" != "$default" ]; then
        rm -rf "$fwtarget/@nixosGenerationsDir@/$assessName"
    fi

    echo "installing nixos generations..."
    addAllEntries "$default" "$fwtarget" "$numGenerations"
    installTryboot
elif [ -n "$fwtarget" ]; then
    echo "installing nixos-generation-independent firmware..."
    @installFirmwareBuilder@ -c "$default" -d "$fwtarget"

    echo "installing nixos generations..."
    addAllEntries "$default" "$fwtarget" "$numGenerations"
fi

if [ -n "$boottarget" ]; then
    echo "'-b $boottarget' isn't used when loading the kernel directly with \`kernel\`: "\
         "kernels are copied directly to <firmware-dir>"
    exit 0
fi

echo "generational bootloader installed"
