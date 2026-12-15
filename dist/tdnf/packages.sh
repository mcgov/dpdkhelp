#! /bin/bash
# SPDX-License-Identifier: MIT
# package names for tdnf distros (azure linux). sourced by dist/lib.sh and dist/common/*.sh
# shellcheck disable=SC2034

# name (usually the command) -> native package(s), used by 'dist/run.sh install <name>' and require-command hints
declare -A PACKAGES=(
    [cmake]=cmake
    [gcc]=gcc
    [git]=git
    [iperf]=iperf3
    [iperf3]=iperf3
    [lspci]=pciutils
    [make]=make
    [meson]=meson
    [ninja]=ninja-build
    [pkg-config]=pkgconf
    [python3]=python3
    [tar]=tar
    [tcpdump]=tcpdump
    [wget]=wget
    [ethtool]=ethtool
    [ip]=iproute
    [jq]=jq
)

# rdma-core and dpdk build dependencies
BUILD_DEPS=(
    build-essential gcc make cmake ninja-build pkgconf git wget tar pciutils iproute python3
    numactl-devel libnl3-devel systemd-devel elfutils-libelf-devel kernel-headers
)
# meson and pyelftools fall back to pip (ensure-python-tools) when they aren't packaged
OPTIONAL_BUILD_DEPS=( meson python3-pyelftools libpcap-devel )
