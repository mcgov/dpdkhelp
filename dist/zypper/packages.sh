#! /bin/bash
# SPDX-License-Identifier: MIT
# package names for zypper distros (sles). sourced by dist/lib.sh and dist/common/*.sh
# shellcheck disable=SC2034

# name (usually the command) -> native package(s), used by 'dist/run.sh install <name>' and require-command hints
declare -A PACKAGES=(
    [cmake]=cmake
    [gcc]=gcc
    [git]=git
    [iperf]=iperf
    [iperf3]=iperf
    [lspci]=pciutils
    [make]=make
    [meson]=meson
    [ninja]=ninja
    [pkg-config]=pkg-config
    [python3]=python3
    [tar]=tar
    [tcpdump]=tcpdump
    [wget]=wget
    [ethtool]=ethtool
    [ip]=iproute2
    [jq]=jq
    [dpdk-dev]=dpdk-devel
)

# rdma-core and dpdk build dependencies, sles 15 needs the development tools module (see enable-repos.sh)
BUILD_DEPS=(
    gcc make cmake ninja pkg-config git wget tar pciutils iproute2 python3
    libnuma-devel libnl3-devel libelf-devel
)
# meson and pyelftools fall back to pip (ensure-python-tools) when they aren't packaged.
# sles 15's python3 is 3.6, too old for pip meson, so try a newer python too.
# systemd-devel is optional: sles 15 sp5/sp6 images ship a libsystemd0 newer than the
# systemd-devel in their update repos (LTSS skew), and neither rdma-core nor dpdk needs it.
OPTIONAL_BUILD_DEPS=( meson python3-pyelftools python311 systemd-devel )
# These libpcap.pc versions advertise private link dependencies that libpcap-devel
# doesn't pull in. Install the set together or leave optional pcap support off.
case "$DIST_ID:$DIST_VERSION" in
    sles:15.5) OPTIONAL_BUILD_DEPS+=( "libpcap-devel dbus-1-devel" ) ;;
    sles:15.6) OPTIONAL_BUILD_DEPS+=( "libpcap-devel dbus-1-devel systemd-devel" ) ;;
    *) OPTIONAL_BUILD_DEPS+=( libpcap-devel ) ;;
esac
