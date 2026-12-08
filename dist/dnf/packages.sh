#! /bin/bash
# SPDX-License-Identifier: MIT
# package names for dnf distros (rhel, almalinux, rocky, oracle linux). sourced by dist/lib.sh and dist/common/*.sh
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
    [pkg-config]=pkgconf-pkg-config
    [python3]=python3
    [tar]=tar
    [tcpdump]=tcpdump
    [wget]=wget
    [ethtool]=ethtool
    [ip]=iproute
    [jq]=jq
    [dpdk-dev]=dpdk-devel
)

# rdma-core and dpdk build dependencies, most -devel packages are in the crb repo (see enable-repos.sh)
BUILD_DEPS=(
    gcc make cmake ninja-build pkgconf-pkg-config git wget tar pciutils iproute python3
    numactl-devel libnl3-devel systemd-devel elfutils-libelf-devel
)
# meson and pyelftools fall back to pip (ensure-python-tools) when they aren't packaged
OPTIONAL_BUILD_DEPS=( meson python3-pyelftools libpcap-devel )
