#! /bin/bash
# SPDX-License-Identifier: MIT
# build and install rdma-core from the source in the current directory
# script dir
SCRIPT_DIR=$(readlink -f "$(dirname "$0")")
# install/.dpdkcache
CACHE_DIR="$(dirname "$SCRIPT_DIR")/.dpdkcache"
DIST_DIR="$(dirname "$(dirname "$SCRIPT_DIR")")/dist"
# shellcheck disable=SC1091
source "$DIST_DIR/lib.sh"
require-command cmake make gcc pkg-config getopt

OPTIONS="h"
LONGOPTIONS="32bit,help"
# Parse the options
PARSED=$(getopt --options=$OPTIONS --longoptions=$LONGOPTIONS --name "$0" -- "$@")
# shellcheck disable=SC2181
if [[ $? -ne 0 ]]; then
    # If getopt has complained about wrong arguments, print the error message and exit
    exit 2
fi

# Use eval to properly handle the parsed options
eval set -- "$PARSED"
DPDK_BUILD_32BIT=""
# Process the options
while true; do
    case "$1" in
        -h|--help)
            echo "Usage: $0 [--32bit] [--help]"
            exit 0
            ;;
        --32bit)
            DPDK_BUILD_32BIT="true"
            shift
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

CMAKE_ARGS_I386='-DIN_PLACE=0 -DNO_MAN_PAGES=1 -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_C_COMPILER=/usr/bin/i686-linux-gnu-gcc -DCMAKE_C_FLAGS=-m32'
CMAKE_ARGS_DEFAULT='-DIN_PLACE=0 -DNO_MAN_PAGES=1 -DCMAKE_INSTALL_PREFIX=/usr'
if [[ -n "$DPDK_BUILD_32BIT" ]]; then
    # only implemented for apt, the run script fails loudly on other distros
    "$DIST_DIR/run.sh" install-32bit-toolchain || die "could not install the 32 bit toolchain"
    CMAKE_ARGS="$CMAKE_ARGS_I386"
    export PKG_CONFIG_LIBDIR=/usr/lib/i386-linux-gnu/pkgconfig
else
    CMAKE_ARGS="$CMAKE_ARGS_DEFAULT"
fi
require-file ./CMakeLists.txt "run $0 from the rdma-core source directory"
# shellcheck disable=SC2086
cmake $CMAKE_ARGS . \
|| { echo "cmake for rdma-core failed!" ; exit 1; }

sudo make -j \
|| { echo "make for rdma-core failed!" ; exit 1; }

sudo make install -j \
|| { echo "make install for rdma-core failed!" ; exit 1; }

exit 0