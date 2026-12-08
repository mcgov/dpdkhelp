#! /bin/bash
# SPDX-License-Identifier: MIT
# package names for apt distros (ubuntu, debian). sourced by dist/lib.sh and dist/common/*.sh
# shellcheck disable=SC2034

# name (usually the command) -> native package(s), used by 'dist/run.sh install <name>' and require-command hints
declare -A PACKAGES=(
    [cmake]=cmake
    [gcc]=gcc
    [git]=git
    [iperf]="iperf iperf3"
    [iperf3]=iperf3
    [lspci]=pciutils
    [make]=make
    [meson]=meson
    [ninja]=ninja-build
    [pkg-config]=pkg-config
    [python3]=python3
    [sockperf]=sockperf
    [tar]=tar
    [tcpdump]=tcpdump
    [wget]=wget
    [ethtool]=ethtool
    [ip]=iproute2
    [jq]=jq
    [dpdk-dev]=dpdk-dev
)

# rdma-core and dpdk build dependencies, on top of 'apt-get build-dep dpdk rdma-core'
BUILD_DEPS=(
    build-essential cmake ninja-build meson pkg-config git wget tar pciutils iproute2
    python3 python3-pyelftools libnuma-dev libnl-3-dev libnl-route-3-dev libudev-dev
    libpcap-dev libelf-dev
)
