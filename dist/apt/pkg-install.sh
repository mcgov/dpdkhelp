#! /bin/bash
# SPDX-License-Identifier: MIT
# install native packages. usage: dist/run.sh pkg-install <package> [package...]
[[ $# -gt 0 ]] || { echo "usage: $0 <package> [package...]" 1>&2; exit 1; }
exec "$(dirname "$(readlink -f "$0")")/apt-retry.sh" install -y -q "$@"
