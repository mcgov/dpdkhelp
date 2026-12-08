#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# enable the deb-src repos so 'apt-get build-dep' works, on ubuntu and debian.
# handles deb822 *.sources files (ubuntu >= 24.04, debian >= 13) and legacy sources.list files.
# usage: dist/run.sh enable-repos

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

changed=0
shopt -s nullglob
for sources in /etc/apt/sources.list.d/*.sources; do
    # add deb-src to every stanza's Types line that doesn't have it
    if grep -E '^Types:' "$sources" | grep -qv 'deb-src'; then
        sudo sed -i -E '/^Types:/{/deb-src/!s/[[:space:]]*$/ deb-src/}' "$sources" \
            || die "could not enable deb-src in $sources"
        echo "enabled deb-src in $sources"
        changed=1
    fi
done
for list in /etc/apt/sources.list /etc/apt/sources.list.d/*.list; do
    [[ -f "$list" ]] || continue
    # skip files that already have deb-src lines enabled
    grep -qE '^[[:space:]]*deb-src[[:space:]]' "$list" && continue
    grep -qE '^[[:space:]]*deb[[:space:]]' "$list" || continue
    sed -nE 's/^[[:space:]]*deb([[:space:]])/deb-src\1/p' "$list" | sudo tee -a "$list" > /dev/null \
        || die "could not add deb-src lines to $list"
    echo "enabled deb-src in $list"
    changed=1
done

if ! grep -rqsE '^[[:space:]]*deb-src[[:space:]]|^Types:.*deb-src' /etc/apt/sources.list /etc/apt/sources.list.d/; then
    die "no deb-src repos found in /etc/apt/sources.list or /etc/apt/sources.list.d after enabling them," \
        "'apt-get build-dep' will fail on $DIST_NAME"
fi
((changed)) || echo "deb-src repos were already enabled"
# always refresh: an image can ship with deb-src enabled but no source indices fetched
"$DIST_DIR/run.sh" pkg-refresh || die "apt-get update failed after enabling deb-src"
apt-cache showsrc dpdk 2> /dev/null | grep -q '^Package:' \
    || die "deb-src is enabled but 'apt-cache showsrc dpdk' finds nothing on $DIST_NAME;" \
        "check the deb-src entries in /etc/apt/sources.list*"
exit 0
