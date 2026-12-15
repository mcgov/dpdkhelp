#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# run a distro specific verb: dist/run.sh <verb> [args...]
# the script is dist/<family>/<verb>.sh, falling back to dist/common/<verb>.sh.
# see dist/README.md for the verbs and conventions.

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/lib.sh"
require-dist

function list_verbs() {
    local dir f
    for dir in "$DIST_DIR/$DIST_FAMILY" "$DIST_DIR/common"; do
        for f in "$dir"/*.sh; do
            [[ -f "$f" ]] || continue
            f="${f##*/}"
            [[ "$f" == "packages.sh" ]] || echo "${f%.sh}"
        done
    done | sort -u | tr '\n' ' '
}

case "$1" in
    ""|-h|--help)
        echo "Usage: $0 <verb> [args...]"
        echo "  runs dist/$DIST_FAMILY/<verb>.sh or dist/common/<verb>.sh"
        echo "  detected: $DIST_NAME (ID=$DIST_ID VERSION=$DIST_VERSION family=$DIST_FAMILY)"
        echo "  verbs: $(list_verbs)"
        exit 0
        ;;
esac

VERB="$1"
shift
for script in "$DIST_DIR/$DIST_FAMILY/$VERB.sh" "$DIST_DIR/common/$VERB.sh"; do
    [[ -f "$script" ]] && exec bash "$script" "$@"
done
die "'$VERB' is not implemented for $DIST_NAME (family $DIST_FAMILY)." \
    "Add dist/$DIST_FAMILY/$VERB.sh or dist/common/$VERB.sh. Available verbs: $(list_verbs)"
