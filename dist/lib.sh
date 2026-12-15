#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# shared helpers for every script in this repo, see dist/README.md. source it at the top of a script:
#   source "$(dirname "$(readlink -f "$0")")/../dist/lib.sh"
#   require-command git wget tar
# sourcing detects the distro and sets:
#   DIST_DIR        absolute path of dist/
#   DIST_ID         ID from /etc/os-release (ubuntu, debian, rhel, almalinux, rocky, ol, azurelinux, sles, ...)
#   DIST_VERSION    VERSION_ID from /etc/os-release (ex: 24.04, 9.6, 15.7)
#   DIST_MAJOR      major part of DIST_VERSION (ex: 24, 9, 15)
#   DIST_FAMILY     package manager family: apt, dnf, tdnf or zypper (override with env DIST_FAMILY)
#   DIST_NAME       PRETTY_NAME, for messages
# detection doesn't exit, so scripts that run on a workstation can use require-command.
# scripts that need the distro (package installs, dist/run.sh verbs) call require-dist.

# shellcheck disable=SC2034
DIST_DIR="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"
DIST_SUPPORTED_FAMILIES="apt dnf tdnf zypper"
# python venv for meson/pyelftools when the distro's are too old (see common/ensure-python-tools.sh)
DIST_VENV_DIR="/opt/dpdkhelp-venv"
# meson native file that points python3 at the venv, only exists when the PATH python3 can't be used
DIST_MESON_NATIVE_FILE="$DIST_VENV_DIR/meson-native.ini"

function _dist_host() {
    hostname 2> /dev/null || cat /proc/sys/kernel/hostname
}

function die() {
    # usage: die <message...> ; print an error with the host and script name, then exit 1
    echo "[$(_dist_host)] ERROR: ${0##*/}: $*" 1>&2
    exit 1
}

function warn() {
    echo "[$(_dist_host)] WARNING: ${0##*/}: $*" 1>&2
}

function dist_family_for() {
    # usage: dist_family_for <ID> [ID_LIKE] ; prints the package manager family or nothing
    local id pm
    for id in "$1" ${2:-}; do
        case "$id" in
            ubuntu|debian) echo apt; return 0 ;;
            rhel|almalinux|rocky|ol|centos|fedora) echo dnf; return 0 ;;
            azurelinux|mariner) echo tdnf; return 0 ;;
            sles|sled|sle*|opensuse*|suse) echo zypper; return 0 ;;
        esac
    done
    # unknown distro, fall back to the package manager on the box
    for pm in apt-get tdnf dnf zypper; do
        if command -v "$pm" > /dev/null 2>&1; then
            [[ "$pm" == "apt-get" ]] && pm=apt
            echo "$pm"
            return 0
        fi
    done
    return 1
}

function dist_detect() {
    # sets the DIST_* variables, returns 1 (with DIST_ERROR set) if the distro isn't supported
    DIST_ERROR=""
    if ! [[ -r /etc/os-release ]]; then
        DIST_ERROR="/etc/os-release not found, can't detect the distro"
        DIST_NAME="unknown"
        DIST_FAMILY=""
        return 1
    fi
    local id version like name
    # read in a subshell so os-release doesn't clobber the caller's variables
    IFS=$'\t' read -r id version like name < <(
        # shellcheck disable=SC1091
        source /etc/os-release
        printf '%s\t%s\t%s\t%s\n' "$ID" "$VERSION_ID" "${ID_LIKE:--}" "${PRETTY_NAME:-$ID $VERSION_ID}"
    )
    [[ "$like" == "-" ]] && like=""
    DIST_ID="$id"
    DIST_VERSION="$version"
    DIST_MAJOR="${version%%.*}"
    DIST_NAME="$name"
    if [[ -z "${DIST_FAMILY:-}" ]]; then
        DIST_FAMILY=$(dist_family_for "$id" "$like") || {
            DIST_ERROR="unsupported distro '$name' (ID=$id ID_LIKE=$like). Supported package manager families:"
            DIST_ERROR+=" $DIST_SUPPORTED_FAMILIES. Set DIST_FAMILY=<family> to force one, see dist/README.md"
            return 1
        }
    fi
    if [[ " $DIST_SUPPORTED_FAMILIES " != *" $DIST_FAMILY "* ]]; then
        DIST_ERROR="DIST_FAMILY='$DIST_FAMILY' is not one of: $DIST_SUPPORTED_FAMILIES"
        DIST_FAMILY=""
        return 1
    fi
    export DIST_ID DIST_VERSION DIST_MAJOR DIST_NAME DIST_FAMILY
}

function require-dist() {
    # exits if the distro wasn't detected, for scripts that install packages or run dist verbs
    [[ -n "${DIST_FAMILY:-}" ]] || die "$DIST_ERROR"
}

function dist_package_for() {
    # usage: dist_package_for <name> ; prints the native package(s) for a name in dist/<family>/packages.sh
    local packages_file="$DIST_DIR/${DIST_FAMILY:-}/packages.sh"
    [[ -n "${DIST_FAMILY:-}" ]] && [[ -f "$packages_file" ]] || return 1
    (
        declare -A PACKAGES
        # shellcheck disable=SC1090
        source "$packages_file"
        [[ -n "${PACKAGES[$1]:-}" ]] && echo "${PACKAGES[$1]}"
    )
}

function require-command() {
    # usage: require-command <command> [command...]
    # exits with an error naming every missing command and the package that provides it
    local cmd missing=() pkg
    for cmd in "$@"; do
        # sbin isn't in a regular user's PATH on some distros (sles), but the scripts run those with sudo
        command -v "$cmd" > /dev/null 2>&1 || [[ -x "/usr/sbin/$cmd" ]] || [[ -x "/sbin/$cmd" ]] \
            || missing+=( "$cmd" )
    done
    [[ ${#missing[@]} -eq 0 ]] && return 0
    for cmd in "${missing[@]}"; do
        if pkg=$(dist_package_for "$cmd"); then
            echo "[$(_dist_host)] ERROR: ${0##*/}: required command '$cmd' not found." \
                "On $DIST_NAME it's in package '$pkg', install it with: $DIST_DIR/run.sh install $cmd" 1>&2
        elif [[ -n "${DIST_FAMILY:-}" ]]; then
            echo "[$(_dist_host)] ERROR: ${0##*/}: required command '$cmd' not found on $DIST_NAME" \
                "(no package for '$cmd' in dist/$DIST_FAMILY/packages.sh)" 1>&2
        else
            echo "[$(_dist_host)] ERROR: ${0##*/}: required command '$cmd' not found" 1>&2
        fi
    done
    exit 1
}

function require-file() {
    # usage: require-file <path> [why] ; exits with an error if the path doesn't exist
    [[ -e "$1" ]] || die "required file '$1' not found${2:+: $2}"
}

function retry() {
    # usage: retry <attempts> <command...> ; retries with a linear backoff of RETRY_DELAY (default 15) seconds
    local attempts="$1" attempt rc=1
    shift
    for ((attempt = 1; attempt <= attempts; attempt++)); do
        "$@" && return 0
        rc=$?
        warn "'$*' failed with $rc (attempt $attempt/$attempts)"
        ((attempt < attempts)) && sleep $((attempt * ${RETRY_DELAY:-15}))
    done
    echo "[$(_dist_host)] ERROR: ${0##*/}: '$*' failed after $attempts attempts" 1>&2
    return "$rc"
}

function pkg_retry() {
    # usage: pkg_retry <not-found regex> <package manager command...>
    # retries like retry(), but fails right away if the output matches the not-found regex,
    # since a package that doesn't exist won't appear by retrying
    local not_found="$1" attempt rc=1 log
    shift
    log=$(mktemp) || die "mktemp failed"
    for ((attempt = 1; attempt <= ${PKG_RETRY_ATTEMPTS:-5}; attempt++)); do
        "$@" 2>&1 | tee "$log"
        rc=${PIPESTATUS[0]}
        [[ $rc -eq 0 ]] && { rm -f "$log"; return 0; }
        if grep -qiE "$not_found" "$log"; then
            echo "[$(_dist_host)] ERROR: ${0##*/}: packages missing or not installable on $DIST_NAME:" 1>&2
            grep -iE "$not_found" "$log" | sed 's/^/    /' 1>&2
            echo "    fix the names in dist/$DIST_FAMILY/packages.sh or enable the repo that has them" \
                "in dist/$DIST_FAMILY/enable-repos.sh" 1>&2
            rm -f "$log"
            return "$rc"
        fi
        warn "'$*' failed with $rc (attempt $attempt/${PKG_RETRY_ATTEMPTS:-5})"
        ((attempt < ${PKG_RETRY_ATTEMPTS:-5})) && sleep $((attempt * ${RETRY_DELAY:-15}))
    done
    rm -f "$log"
    echo "[$(_dist_host)] ERROR: ${0##*/}: '$*' failed after ${PKG_RETRY_ATTEMPTS:-5} attempts" 1>&2
    return "$rc"
}

function wait_for_cloud_init() {
    # cloud-init installs packages on first boot and holds the package manager lock
    command -v cloud-init > /dev/null 2>&1 || return 0
    timeout "${DIST_LOCK_TIMEOUT:-600}" cloud-init status --wait > /dev/null 2>&1 \
        || warn "cloud-init didn't report done, continuing"
}

function version_ge() {
    # usage: version_ge <available> <required> ; returns 0 if available >= required
    [[ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n 1)" == "$2" ]]
}

dist_detect
