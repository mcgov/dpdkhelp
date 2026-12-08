#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# make sure meson >= MESON_MIN (default 0.57) is installed and its python can import elftools, and that
# the python3 on PATH can import elftools too: dpdk's build uses meson's find_installation('python3').
# if the distro packages don't provide that, install meson and pyelftools into a venv in $VENV_DIR
# (default /opt/dpdkhelp-venv). meson is linked into /usr/local/bin; if the PATH python3 is the problem
# (ex: python 3.6 on sles 15), DIST_MESON_NATIVE_FILE points meson's python3 at the venv, and
# install-dpdk.sh passes it to 'meson setup --native-file'.
# usage: dist/run.sh ensure-python-tools

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

MESON_MIN="${MESON_MIN:-0.57}"
VENV_DIR="${VENV_DIR:-$DIST_VENV_DIR}"

function meson_ok() {
    local meson version python
    meson=$(command -v meson) || { echo "meson not found"; return 1; }
    version=$(meson --version 2> /dev/null) || { echo "$meson --version failed"; return 1; }
    version_ge "$version" "$MESON_MIN" || { echo "meson $version at $meson is older than $MESON_MIN"; return 1; }
    # dpdk's build scripts run with the python meson runs with
    python=$(head -n 1 "$(readlink -f "$meson")" | sed -n 's/^#! *//p' | awk '{ print ($1 ~ /env$/) ? $2 : $1 }')
    [[ -n "$python" ]] || python=python3
    "$python" -c 'import elftools' 2> /dev/null \
        || { echo "meson's python ($python) can't import elftools"; return 1; }
    echo "meson $version at $meson with $python is ok"
}

function path_python_ok() {
    python3 -c 'import elftools' 2> /dev/null && { echo "python3 on PATH can import elftools"; return 0; }
    echo "python3 on PATH ($(command -v python3 || echo missing)) can't import elftools"
    return 1
}

need_meson="" need_python=""
reason=$(meson_ok) || need_meson=1
echo "$reason"
python_reason=$(path_python_ok) || need_python=1
echo "$python_reason"
if [[ -z "$need_meson$need_python" ]]; then
    sudo rm -f "$DIST_MESON_NATIVE_FILE"
    exit 0
fi
echo "installing meson and pyelftools into $VENV_DIR"

# pick the newest python3 >= 3.8 on the box
PYTHON=""
for candidate in python3.14 python3.13 python3.12 python3.11 python3.10 python3.9 python3.8 python3; do
    command -v "$candidate" > /dev/null 2>&1 || continue
    if "$candidate" -c 'import sys, venv; sys.exit(sys.version_info < (3, 8))' 2> /dev/null; then
        PYTHON=$(command -v "$candidate")
        break
    fi
done
[[ -n "$PYTHON" ]] || die "no python3 >= 3.8 with the venv module found on $DIST_NAME, can't install meson." \
    "Add a newer python to BUILD_DEPS in dist/$DIST_FAMILY/packages.sh"

if ! [[ -x "$VENV_DIR/bin/pip" ]]; then
    sudo "$PYTHON" -m venv "$VENV_DIR" || die "could not create a venv in $VENV_DIR with $PYTHON"
fi
retry 3 sudo "$VENV_DIR/bin/pip" install --quiet --upgrade pip meson pyelftools \
    || die "pip could not install meson and pyelftools into $VENV_DIR"
if [[ -n "$need_meson" ]]; then
    sudo ln -sf "$VENV_DIR/bin/meson" /usr/local/bin/meson \
        || die "could not link $VENV_DIR/bin/meson into /usr/local/bin"
    hash -r
    reason=$(meson_ok) || die "meson still isn't usable after installing it in $VENV_DIR: $reason." \
        "Is /usr/local/bin before /usr/bin in PATH ($PATH)?"
    echo "$reason"
fi
if [[ -n "$need_python" ]]; then
    # meson's python module reads the 'python' entry; 'python3' covers find_program('python3')
    printf "[binaries]\npython = '%s'\npython3 = '%s'\n" "$VENV_DIR/bin/python3" "$VENV_DIR/bin/python3" | sudo tee "$DIST_MESON_NATIVE_FILE" > /dev/null \
        || die "could not write $DIST_MESON_NATIVE_FILE"
    "$VENV_DIR/bin/python3" -c 'import elftools' \
        || die "$VENV_DIR/bin/python3 can't import elftools after installing pyelftools"
    echo "dpdk builds will use $VENV_DIR/bin/python3 through $DIST_MESON_NATIVE_FILE"
fi
