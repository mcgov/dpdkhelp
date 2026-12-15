# dist/: distro-specific code

Everything that depends on the distro (package managers, package names, repo
setup, firewall) lives here. Scripts elsewhere in the repo never call `apt`,
`dnf`, `tdnf` or `zypper` directly, and they never reference
`dist/<family>/` paths.

## Conventions

Scripts call a **verb** through the dispatcher:

```bash
"$REPO/dist/run.sh" install tcpdump       # install by logical name
"$REPO/dist/run.sh" install-build-deps    # dpdk + rdma-core build deps
"$REPO/dist/run.sh" disable-firewall
"$REPO/dist/run.sh" info                  # show the detected distro
"$REPO/dist/run.sh" --help                # list the verbs
```

`run.sh` detects the distro family and runs the first of these that exists:

1. `dist/<family>/<verb>.sh`
2. `dist/common/<verb>.sh`

If neither exists, or the distro isn't supported, the script exits with an
error that names the verb, the distro and the verbs that are available.

To get the helpers, a script sources `dist/lib.sh` at the top. The
`require-*` checks then run before any work starts:

```bash
source "$(dirname "$(readlink -f "$0")")/../dist/lib.sh"
require-command git meson ninja   # fails, naming the missing command and the package that provides it
require-file "$DIR/meson.build" "run from a dpdk source tree"
require-dist                      # only if the script needs a supported distro
```

`lib.sh` provides `die`, `warn`, `require-command`, `require-file`,
`require-dist`, `retry`, `pkg_retry`, `version_ge` and `wait_for_cloud_init`.
Sourcing it sets `DIST_ID`, `DIST_VERSION`, `DIST_MAJOR`, `DIST_FAMILY` and
`DIST_NAME`. Detection itself never exits, so scripts that run on the
workstation (az-hotplug, run-l3fwd, ...) can still use `require-command`.
To force a family, set `DIST_FAMILY=apt|dnf|tdnf|zypper`.

### Families

| family | distros |
| --- | --- |
| apt | ubuntu, debian |
| dnf | rhel, almalinux, rocky, ol (oracle), centos, fedora |
| tdnf | azurelinux, mariner |
| zypper | sles, opensuse |

If the distro ID is unknown, the family is chosen from whichever package
manager binary exists.

### What each family must provide

| file | required | purpose |
| --- | --- | --- |
| `packages.sh` | yes | `PACKAGES` map (name → native packages), `BUILD_DEPS`, optional `OPTIONAL_BUILD_DEPS` |
| `pkg-install.sh <pkgs...>` | yes | non-interactive install, with retries for lock/network errors |
| `pkg-refresh.sh` | yes | refresh the metadata |
| `enable-repos.sh` | no | enable the repos the build deps need (deb-src, CRB, SLES modules) |
| `install-build-deps.sh` | no | override of the common flow (apt uses `build-dep`) |
| `install-32bit-toolchain.sh` | no | i386 toolchain for `install-rdma-core.sh --32bit` (apt only) |
| `install-kernel-build-deps.sh` | no | deps for `install/linux/kernel-install.sh` |

Common verbs: `install`, `install-build-deps` (enable-repos → refresh →
BUILD_DEPS → OPTIONAL_BUILD_DEPS → ensure-python-tools), `ensure-python-tools`
(meson ≥ 0.57 and pyelftools, using a venv in `/opt/dpdkhelp-venv` if the
distro's versions are too old), `disable-firewall`, `info`.

`dist/run.sh install <name>` errors out on any name that has no entry in the
family's `PACKAGES` map, so when a script gains a new dependency, add it to
every `packages.sh`.

### Adding a distro

1. If the distro uses one of the existing package managers, add its
   os-release `ID` to `dist_family_for` in `lib.sh`. Otherwise create
   `dist/<family>/` with the required files.
2. Add the image to `test/distros.txt` and run
   `test/distro-build-test.sh <name>`.
3. Update the status table below.

### Non-ubuntu gotchas the layer already handles

- `sudo` on RHEL, SUSE and Azure Linux resets `PATH` (no `/usr/local/bin`)
  and drops `PKG_CONFIG_PATH`.
- DPDK installs to `/usr/local/lib64`, which isn't on the default
  pkg-config or ld.so path there. `install-dpdk.sh` adds it.
- The default python on SLES 15 is 3.6, which is too old for current meson.
- Ordinary users on SLES don't have `/usr/sbin` in `PATH`. `require-command`
  also looks there.
- MANA detection uses sysfs (vendor `0x1414`, device `0x00ba`) rather than
  `lspci`, which isn't always installed.

## Test status

Build test means: `test/distro-build-test.sh <name>` (deps, rdma-core 59.0
tarball build, dpdk v25.11 git build, then check DPDK metadata, testpmd, MANA
libraries and the installed `l3fwd`, `symmetric_mp` and `devname` executables). Last full run: 2026-11-23,
Standard_D2s_v5 in westus3. The OOT MANA driver hasn't been verified on
any distro yet.

| distro | test name | build test | notes |
| --- | --- | --- | --- |
| Ubuntu 22.04 | ubuntu2204 | pass |  |
| Ubuntu 24.04 | ubuntu2404 | pass |  |
| Ubuntu 26.04 | ubuntu2604 | pass |  |
| Debian 12 | debian12 | pass |  |
| Debian 13 | debian13 | pass | image ships without source indices; enable-repos always refreshes |
| RHEL 9.6 | rhel96 | pass |  |
| RHEL 10.0 | rhel10 | pass |  |
| AlmaLinux 9 | alma9 | pass |  |
| AlmaLinux 10 | alma10 | pass |  |
| Rocky 9 | rocky9 | pass | marketplace plan terms are accepted by the harness |
| Rocky 10 | rocky10 | pass | marketplace plan terms are accepted by the harness |
| Oracle Linux 9 | oracle9 | pass | LVM image; root LV is grown to fill the 64G disk |
| Oracle Linux 10 | oracle10 | pass | image has no `tar`; root LV is grown to fill the 64G disk |
| Azure Linux 3 | azurelinux3 | pass |  |
| Azure Linux 4 | - | pending | no marketplace image in westus3 yet |
| SLES 15 SP5 | sles15sp5 | pass | static examples verified 2026-12-15 with libpcap-devel and dbus-1-devel |
| SLES 15 SP6 | sles15sp6 | pass | static examples verified 2026-12-15 without optional libpcap (no matching systemd-devel) |
| SLES 15 SP7 | sles15sp7 | pass |  |
| SLES 16 | sles16 | pass |  |
