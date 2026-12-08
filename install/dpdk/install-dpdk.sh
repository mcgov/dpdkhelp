#! /bin/bash
# shellcheck disable=SC2002,SC2015
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

SCRIPT_DIR=$(readlink -f "$(dirname "$0")")
UTIL_DIR=$(dirname "$(dirname "$SCRIPT_DIR")")/util
source "$UTIL_DIR/functions.sh"
# shellcheck disable=SC1091
source "$(dirname "$(dirname "$SCRIPT_DIR")")/dist/lib.sh"
require-command meson ninja pkg-config gcc make getopt

OPTIONS="d:h"
LONGOPTIONS="dir:,build-only,help,asan"

# Parse the options
PARSED=$(getopt --options=$OPTIONS --longoptions=$LONGOPTIONS --name "$0" -- "$@")
# shellcheck disable=SC2181
if [[ $? -ne 0 ]]; then
    # If getopt has complained about wrong arguments, print the error message and exit
    exit 2
fi

# Use eval to properly handle the parsed options
eval set -- "$PARSED"
# Initialize variables
DPDK_DIR=""
INSTALL_DPDK='true'
MAX_LCORES=128
# Process the options
while true; do
    case "$1" in
        -h|--help)
            echo "Usage: $0 [-d|--dir <dpdk_dir>] [-h|--help]"
            echo "This script builds dpdk."
            echo "  if -d|--dir is not specified, the script will use the current directory."
            exit 0
            ;;
        -d|--dir)
            DPDK_DIR="$2"
            cd "$DPDK_DIR" || {
                echo "ERROR: $0 could not change to directory $DPDK_DIR"
                exit 1;
            }
            shift 2
            ;;
        --build-only)
            INSTALL_DPDK=""
            shift
            ;;
        --asan)
            ENABLE_ASAN='true'
            shift
            ;;
        --max-lcores)
            MAX_LCORES="$2"
            shift 2
            ;;
        --)
            shift
            break
            ;;
        *)
            echo "Unknown option: $1"
            exit 3
            ;;
    esac
done

[[ "$1" == "--debug" ]] && BUILD_TYPE_ARG=( "--buildtype=debug" )
[[ -n "$ENABLE_ASAN" ]] && BUILD_TYPE_ARG+=( "-Db_sanitize=address" )

# this is ugly, but we need to patch symmetric_mp
cp "$SCRIPT_DIR"/symmetric_mp_main.c ./examples/multi_process/symmetric_mp/main.c \
&& echo "copied patched symmetric_mp main.c to examples/multi_process/symmetric_mp/main.c" \
|| {
    echo "ERROR: Could not copy patched symmetric_mp main.c, test will not work on MANA!"
    exit 1;
}
echo "export ASAN_SYMBOLIZER_PATH=\$( which llvm-symbolizer )" >> ~/.bashrc
# CC=clang CXX=clang++
# set the 'max cores' build argument for DPDK.
# doing this dynamically is a little weird, the max by default is 128
# but we now have sizes with > 300 cores and the max in dpdk is 512
# I'm leaving this code here.... but... apparently setting this higher 
# reduces the pps for some reason
# even if the cores aren't in use.
# max_cores=$(lscpu | grep -P '^CPU\(s\):' | awk ' { print $2 } ')
# [[ "$max_cores" -gt 128 ]] &&  max_cores=$(ceilpow2 "$max_cores") || max_cores=256

NATIVE_FILE_ARG=()
if [[ -f "$DIST_MESON_NATIVE_FILE" ]]; then
    echo "using meson native file $DIST_MESON_NATIVE_FILE: $(tr '\n' ' ' < "$DIST_MESON_NATIVE_FILE")"
    NATIVE_FILE_ARG=(--native-file "$DIST_MESON_NATIVE_FILE")
fi
meson setup "${NATIVE_FILE_ARG[@]}" -Dexamples=l3fwd,multi_process/symmetric_mp,devname \
    -Denable_drivers=net/mana,*/mlx*,bus/vmbus,bus/vdev,net/netvsc,net/ring,net/virtio,net/bonding,bus/auxiliary,common/*,net/vdev_netvsc \
    -Denable_apps=app/test-pmd -Ddisable_drivers=net/failsafe -Dmax_lcores="$MAX_LCORES" --buildtype=debug "${BUILD_TYPE_ARG[@]}" build \
    || { echo  "meson setup failed!"; exit 1; }

for libdir in /lib/clang/*/lib/linux; do
    if [ -d "$libdir" ]; then
        export LD_LIBRARY_PATH="$LD_LIBRARY_PATH:$libdir"
        echo "export LD_LIBRARY_PATH=$LD_LIBRARY_PATH" >> ~/.bashrc
        break
    fi
done

# NOTE: this bashrc update is lost if the image is generalized
echo "export ASAN_OPTIONS=detect_leaks=false" >> ~/.bashrc

# shellcheck disable=SC1090
source ~/.bashrc

cd build \
|| { echo "cd build failed: $?"; exit 1; }

ninja \
|| { echo "ninja build failed!"; exit 1; }

if [[ -n "$INSTALL_DPDK" ]]; then
    sudo ninja install \
    || { echo "ninja install failed!"; exit 1; }
fi

# dpdk installs to /usr/local/lib64 on rhel, sles and azure linux (/usr/local/lib/<triplet> on debian),
# which isn't always in the default pkg-config and ld.so search paths.
PC_FILE=$(find /usr/local/lib* -name libdpdk.pc -print -quit 2> /dev/null)
[[ -n "$PC_FILE" ]] || die "libdpdk.pc not found under /usr/local/lib*, did 'ninja install' work?"
PC_DIR=$(dirname "$PC_FILE")
DPDK_LIB_DIR=$(dirname "$PC_DIR")
if ! pkg-config --exists libdpdk; then
    export PKG_CONFIG_PATH="$PC_DIR${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
    # NOTE: this bashrc update is lost if the image is generalized
    echo "export PKG_CONFIG_PATH=$PKG_CONFIG_PATH" >> ~/.bashrc
fi
sudo ldconfig
if ! sudo ldconfig -p | grep -q "$DPDK_LIB_DIR/librte_eal.so"; then
    echo "$DPDK_LIB_DIR" | sudo tee /etc/ld.so.conf.d/dpdk-local.conf > /dev/null \
    && sudo ldconfig \
    || die "could not add $DPDK_LIB_DIR to the ld.so search path"
fi
pkg-config --exists libdpdk || die "pkg-config can't find libdpdk with PKG_CONFIG_PATH=$PKG_CONFIG_PATH"
echo "installed dpdk $(pkg-config --modversion libdpdk) to $DPDK_LIB_DIR"

sudo cp "$SCRIPT_DIR"/symmetric_mp_main.c /usr/local/share/dpdk/examples/multi_process/symmetric_mp/main.c \
|| { 
    echo "ERROR: Could not copy patched symmetric_mp main.c to /usr/local/share/dpdk/examples/multi_process/symmetric_mp/main.c"; 
    exit 1;    
}
PATH_UPDATE="PATH=$PATH:/usr/local/bin"
for example in "l3fwd" "multi_process/symmetric_mp" "devname"; do
    # sudo resets PATH and PKG_CONFIG_PATH, pass them through so make can find pkg-config and libdpdk
    cd /usr/local/share/dpdk/examples/"$example" \
    && sudo env "PATH=$PATH" "PKG_CONFIG_PATH=$PKG_CONFIG_PATH" make static \
    || {
        echo "Could not build example app $example!";
        
        #exit 1;
    }
    PATH_UPDATE="$PATH_UPDATE:/usr/local/share/dpdk/examples/$example/build"
done
# NOTE: this will get lost if the image is generalized
echo "export $PATH_UPDATE" >> ~/.bashrc

exit 0