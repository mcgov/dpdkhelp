#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github
exec "$(dirname "$(dirname "$(dirname "$(readlink -f "$0")")")")/dist/run.sh" install sockperf
