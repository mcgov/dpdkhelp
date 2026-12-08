#! /bin/bash
# SPDX-License-Identifier: MIT
# install the i686 cross compiler for 32 bit rdma-core/dpdk builds.
# usage: dist/run.sh install-32bit-toolchain
exec "$(dirname "$(readlink -f "$0")")/apt-retry.sh" install -y gcc-i686-linux-gnu pkg-config
