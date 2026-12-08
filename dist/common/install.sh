#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# install packages by their name in dist/<family>/packages.sh (usually the command name).
# usage: dist/run.sh install <name> [name...]    ex: dist/run.sh install tcpdump lspci
# fails before installing anything if a name has no package for this distro.

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

[[ $# -gt 0 ]] || die "usage: $0 <name> [name...]"

natives=()
unmapped=()
for name in "$@"; do
    if pkg=$(dist_package_for "$name"); then
        # a name can map to more than one package
        read -r -a pkgs <<< "$pkg"
        natives+=( "${pkgs[@]}" )
    else
        unmapped+=( "$name" )
    fi
done
[[ ${#unmapped[@]} -eq 0 ]] || die "no package for '${unmapped[*]}' on $DIST_NAME." \
    "Add it to the PACKAGES map in dist/$DIST_FAMILY/packages.sh"

exec "$DIST_DIR/run.sh" pkg-install "${natives[@]}"
