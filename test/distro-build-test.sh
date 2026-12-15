#!/usr/bin/env bash
# Build test for the dist/ layer: deploys an azure VM per distro, copies this
# repo to it, installs build deps and builds rdma-core and dpdk from source.
#
# usage: test/distro-build-test.sh [options] <distro...|--all>
#   --all              test every distro in test/distros.txt (in parallel)
#   --keep             don't delete the resource group afterwards
#   --reuse            use an existing VM of the same name if one exists
#   --location LOC     azure region (default westus3)
#   --size SIZE        vm size (default Standard_D2s_v5)
#   --dpdk-ref REF     dpdk git ref (default v25.11)
#   --rdma-version V   rdma-core release (default 59.0)
#   --log-dir DIR      log root (default logs/distro)
#   --ssh-source CIDR  the only address allowed to ssh to the VMs (default: this
#                      machine's public IP as /32). ssh is never opened to the internet.
#   --allow-nsg-source TAG  service tag that is allowed as an inbound source in the NSG check,
#                      for rules a policy adds to every NSG (repeatable). Internet, '*' and
#                      IP ranges other than --ssh-source are always refused.
#   --list             list known distros
# names are prefixed with lisa-mcgov-distro- for both the RG and the VM.
set -uo pipefail

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$TEST_DIR")"
# shellcheck source=dist/lib.sh
source "$REPO/dist/lib.sh"

command -v az > /dev/null || die "the azure cli 'az' is required: https://aka.ms/azcli"
require-command ssh tar git getopt

DISTRO_TABLE="$TEST_DIR/distros.txt"
PREFIX="${PREFIX:-lisa-mcgov-distro-}"
LOCATION="westus3"
VM_SIZE="Standard_D2s_v5"
DPDK_REF="v25.11"
RDMA_VERSION="59.0"
LOG_ROOT="$REPO/logs/distro"
KEEP=""
REUSE=""
SSH_SOURCE=""
NSG_EXTRA_SOURCES=()
SSH_RULE_PRIORITY=100
ALL=""
SSH_KEY="${SSH_KEY:-$HOME/.ssh/id_rsa}"
ADMIN="${ADMIN_USER:-$USER}"
SSH_OPTS=(-i "$SSH_KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
          -o LogLevel=ERROR -o ConnectTimeout=15 -o ServerAliveInterval=30)

distro_line() {
    awk -v n="$1" '!/^#/ && $1 == n { print; exit }' "$DISTRO_TABLE"
}

all_distros() {
    awk '!/^#/ && NF >= 3 { print $1 }' "$DISTRO_TABLE"
}

ARGS=$(getopt -o h --long all,keep,reuse,list,help,location:,size:,dpdk-ref:,rdma-version:,log-dir:,ssh-source:,allow-nsg-source: -n "$0" -- "$@") \
    || die "bad arguments, see $0 --help"
eval set -- "$ARGS"
while true; do
    case "$1" in
        --all) ALL=1; shift ;;
        --keep) KEEP=1; shift ;;
        --reuse) REUSE=1; shift ;;
        --location) LOCATION="$2"; shift 2 ;;
        --size) VM_SIZE="$2"; shift 2 ;;
        --dpdk-ref) DPDK_REF="$2"; shift 2 ;;
        --rdma-version) RDMA_VERSION="$2"; shift 2 ;;
        --log-dir) LOG_ROOT="$2"; shift 2 ;;
        --ssh-source) SSH_SOURCE="$2"; shift 2 ;;
        --allow-nsg-source) NSG_EXTRA_SOURCES+=("$2"); shift 2 ;;
        --list) all_distros; exit 0 ;;
        -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        --) shift; break ;;
    esac
done

DISTROS=("$@")
[[ -n "$ALL" ]] && mapfile -t DISTROS < <(all_distros)
[[ ${#DISTROS[@]} -gt 0 ]] || die "no distros given; use --all or one of: $(all_distros | xargs)"
for d in "${DISTROS[@]}"; do
    [[ -n "$(distro_line "$d")" ]] || die "unknown distro '$d'; known: $(all_distros | xargs)"
done
require-file "$SSH_KEY.pub" "ssh public key for the vm admin user (set SSH_KEY)"
az account show > /dev/null 2>&1 || die "az is not logged in; run 'az login'"

if [[ -z "$SSH_SOURCE" ]]; then
    require-command curl
    SSH_SOURCE="$(curl -fsS --max-time 10 https://api.ipify.org)" \
        || die "could not look up this machine's public IP for the ssh rule; pass --ssh-source <ip/32>"
fi
[[ "$SSH_SOURCE" == */* ]] || SSH_SOURCE="$SSH_SOURCE/32"
[[ "$SSH_SOURCE" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/([0-9]|[12][0-9]|3[0-2])$ ]] \
    || die "--ssh-source '$SSH_SOURCE' is not an IPv4 CIDR"
case "$SSH_SOURCE" in
    0.0.0.0/*|*/0|*/[1-9]|*/1[0-9]) die "--ssh-source '$SSH_SOURCE' is too wide, ssh must not be opened to the internet" ;;
esac
for tag in "${NSG_EXTRA_SOURCES[@]}"; do
    [[ "$tag" =~ ^[A-Za-z][A-Za-z0-9.]*$ ]] && [[ "${tag,,}" != internet ]] && [[ "${tag,,}" != any ]] \
        || die "--allow-nsg-source '$tag' must be a service tag other than Internet (no '*' or IP ranges)"
done
echo "ssh to the test VMs is allowed only from $SSH_SOURCE (nsg rule priority $SSH_RULE_PRIORITY)"

RUN_STAMP="$(date +%Y%m%d-%H%M%S)"

# script run on the vm; each step logs to ~/distro-test/<step>.log and the
# overall result to ~/distro-test/result
remote_script() {
    cat <<EOF
set -uo pipefail
export RDMA_VERSION="$RDMA_VERSION"
OUT=~/distro-test
mkdir -p "\$OUT"
cd ~
step() {
    local name="\$1"; shift
    echo "=== step \$name: \$*"
    if ( set -o pipefail; "\$@" 2>&1 | tee "\$OUT/\$name.log" ); then
        echo "\$name PASS" >> "\$OUT/result"
    else
        echo "\$name FAIL" >> "\$OUT/result"
        echo "=== step \$name FAILED"
        exit 1
    fi
}
rm -f "\$OUT/result"
step 00-info dpdkhelp/dist/run.sh info
step 01-build-deps dpdkhelp/install/setup/install-build-deps.sh
step 02-get-rdma-core bash -c 'rm -rf ~/src/rdma && mkdir -p ~/src/rdma && cd ~/src/rdma && ~/dpdkhelp/install/rdma/get-rdma-core-tar.sh'
step 03-rdma-core bash -c 'cd ~/src/rdma/rdma-core-$RDMA_VERSION && ~/dpdkhelp/install/rdma/install-rdma-core.sh'
step 04-get-dpdk bash -c 'rm -rf ~/src/dpdk && mkdir -p ~/src && cd ~/src && ~/dpdkhelp/install/dpdk/get-dpdk-git.sh --ref $DPDK_REF'
step 05-dpdk bash -c '~/dpdkhelp/install/dpdk/install-dpdk.sh --dir ~/src/dpdk'
step 06-verify bash -c 'export PKG_CONFIG_PATH=\$(ls -d /usr/local/lib*/pkgconfig /usr/local/lib/*/pkgconfig 2>/dev/null | paste -sd:); pkg-config --modversion libdpdk && command -v dpdk-testpmd && sudo ldconfig -p | grep -E "libmana|librte_net_mana"'
step 07-examples bash -c 'for example in l3fwd multi_process/symmetric_mp devname; do
    app="/usr/local/share/dpdk/examples/\$example/build/\${example##*/}"
    [[ -f "\$app" && -x "\$app" ]] || { echo "missing example executable: \$app"; exit 1; }
done'
echo ALL PASS >> "\$OUT/result"
EOF
}

# grows the LVM volume holding \$HOME (oracle images ship a small one)
grow_lvm_home() {
    cat <<'EOF'
set -u
command -v lvs > /dev/null 2>&1 || exit 0
src=$(findmnt -no SOURCE --target "$HOME")
case "$src" in /dev/mapper/*) ;; *) exit 0 ;; esac
pv=$(sudo pvs --noheadings -o pv_name | head -1 | xargs)
disk="/dev/$(lsblk -no pkname "$pv")"
part="${pv##*[!0-9]}"
command -v growpart > /dev/null 2>&1 || sudo dnf -y -q install cloud-utils-growpart
sudo growpart "$disk" "$part" || true
sudo pvresize "$pv"
sudo lvextend -r -l +100%FREE "$src" || true
df -h "$HOME"
EOF
}

# fail if any NSG in the group allows inbound traffic from a source other than
# $SSH_SOURCE or the --allow-nsg-source service tags
check_nsg() {
    local rg="$1" open allowed
    allowed="$(printf '"%s",' "$SSH_SOURCE" "${NSG_EXTRA_SOURCES[@]}")"
    allowed="[${allowed%,}]"
    open=$(az network nsg list -g "$rg" --query "[].securityRules[?direction=='Inbound' && access=='Allow' && (sourceAddressPrefix!=null && !contains(\`$allowed\`, sourceAddressPrefix) || length(sourceAddressPrefixes[?!contains(\`$allowed\`, @)] || \`[]\`)>\`0\`)][].[name, sourceAddressPrefix || join(',', sourceAddressPrefixes)]" -o tsv | tr '\t\n' '= ') \
        || { echo "could not list the NSG rules in $rg"; return 1; }
    if [[ -n "$open" ]]; then
        echo "ERROR: NSG rules in $rg allow inbound traffic from outside $SSH_SOURCE:" $open
        echo "       if a policy adds these to every NSG and the source is a service tag you trust, pass --allow-nsg-source <tag>"
        return 1
    fi
    echo "nsg ok: inbound allowed only from $SSH_SOURCE${NSG_EXTRA_SOURCES[*]:+ and ${NSG_EXTRA_SOURCES[*]}}"
}

# upload the output of function $3 as ~/$2 and run it with stdin closed, so
# nothing in the script (apt, sudo, ...) can read the rest of it as input
# shellcheck disable=SC2029
run_remote() {
    local target="$1" file="$2" fn="$3"
    "$fn" | ssh "${SSH_OPTS[@]}" "$target" "cat > ~/$file" || return 1
    ssh "${SSH_OPTS[@]}" "$target" "bash ~/$file" < /dev/null
}

test_distro() {
    local name="$1" line family urn rg vm ip log_dir
    line="$(distro_line "$name")"
    read -r _ family urn <<< "$line"
    rg="${PREFIX}${name}"
    vm="${PREFIX}${name}"
    log_dir="$LOG_ROOT/$name/$RUN_STAMP"
    mkdir -p "$log_dir"
    exec > >(tee "$log_dir/harness.log") 2>&1
    echo "### $name ($family) $urn rg=$rg"

    # marketplace images with a purchase plan need their terms accepted first
    if [[ "$(az vm image show --urn "$urn" --query plan -o tsv 2>/dev/null)" != "" ]]; then
        az vm image terms accept --urn "$urn" -o none \
            || { echo "$name FAIL deploy (terms)"; return 1; }
    fi

    if [[ -z "$REUSE" ]] || ! az vm show -g "$rg" -n "$vm" -o none 2>/dev/null; then
        if [[ "$(az group show -n "$rg" --query properties.provisioningState -o tsv 2>/dev/null)" == "Deleting" ]]; then
            echo "waiting for the previous $rg to finish deleting"
            az group wait --deleted -n "$rg" --timeout 1800
        fi
        az group create -n "$rg" -l "$LOCATION" -o none \
            || { echo "$name FAIL deploy (group)"; return 1; }
        # shellcheck disable=SC2015
        # our own NSG, so az vm create doesn't add its default allow-ssh-from-anywhere rule
        az network nsg create -g "$rg" -n "$vm-nsg" -l "$LOCATION" -o none \
            && az network nsg rule create -g "$rg" --nsg-name "$vm-nsg" -n allow-ssh-from-runner \
                --priority "$SSH_RULE_PRIORITY" --direction Inbound --access Allow --protocol Tcp \
                --source-address-prefixes "$SSH_SOURCE" --source-port-ranges '*' \
                --destination-address-prefixes '*' --destination-port-ranges 22 -o none \
            || { echo "$name FAIL deploy (nsg)"; cleanup "$rg"; return 1; }
        az vm create -g "$rg" -n "$vm" --image "$urn" --size "$VM_SIZE" \
            --admin-username "$ADMIN" --ssh-key-values "$SSH_KEY.pub" \
            --os-disk-size-gb 64 --public-ip-sku Standard --nsg "$vm-nsg" \
            --accelerated-networking true -o none \
            || { echo "$name FAIL deploy (vm)"; cleanup "$rg"; return 1; }
    fi
    check_nsg "$rg" || { echo "$name FAIL nsg check"; cleanup "$rg"; return 1; }
    ip=$(az vm show -d -g "$rg" -n "$vm" --query publicIps -o tsv)
    [[ -n "$ip" ]] || { echo "$name FAIL deploy (no ip)"; cleanup "$rg"; return 1; }
    echo "vm $vm is at $ip"

    local target="$ADMIN@$ip" ok=""
    for _ in $(seq 1 30); do
        ssh "${SSH_OPTS[@]}" "$target" true 2>/dev/null && { ok=1; break; }
        sleep 10
    done
    [[ -n "$ok" ]] || { echo "$name FAIL ssh"; cleanup "$rg"; return 1; }
    ssh "${SSH_OPTS[@]}" "$target" 'sudo cloud-init status --wait > /dev/null 2>&1 || true'
    run_remote "$target" grow-home.sh grow_lvm_home

    # some minimal images (oracle 10) don't ship tar, which the copy needs. retry since a
    # first boot package job can hold the rpm lock for a while
    ssh "${SSH_OPTS[@]}" "$target" 'for _ in $(seq 1 20); do command -v tar > /dev/null && break
        for pm in dnf tdnf zypper apt-get; do command -v $pm > /dev/null && { sudo $pm install -y tar; break; }; done
        command -v tar > /dev/null || sleep 15; done' < /dev/null

    # copy the working tree (tracked + modified + new, minus ignored files)
    (cd "$REPO" && git ls-files -co --exclude-standard -z \
        | grep -zvE '^(internal|logs|\.dpdkcache|trex)/|\.tar(\.gz|\.xz)?$|^nohup\.out$' \
        | tar --null -T - -czf - --transform 's,^,dpdkhelp/,') \
        | ssh "${SSH_OPTS[@]}" "$target" 'rm -rf ~/dpdkhelp && tar xzf -' \
        || { echo "$name FAIL copy"; cleanup "$rg"; return 1; }

    run_remote "$target" distro-test.sh remote_script
    local rc=$?
    local fetched=""
    for _ in 1 2 3; do
        ssh "${SSH_OPTS[@]}" "$target" 'tar czf - distro-test' < /dev/null | tar xzf - -C "$log_dir" \
            && { fetched=1; break; }
        sleep 10
    done
    [[ -n "$fetched" ]] || echo "WARNING: could not fetch the per-step logs from $vm, see this log for their output"
    ssh "${SSH_OPTS[@]}" "$target" 'cat /etc/os-release; uname -a' > "$log_dir/os-release" 2>/dev/null

    if [[ $rc -eq 0 ]]; then
        echo "$name PASS"
    else
        echo "$name FAIL at $(grep FAIL "$log_dir/distro-test/result" 2>/dev/null | head -1 | cut -d' ' -f1)"
    fi
    cleanup "$rg"
    return $rc
}

cleanup() {
    if [[ -n "$KEEP" ]]; then
        echo "keeping resource group $1"
    else
        echo "deleting resource group $1 (no wait)"
        az group delete -n "$1" --yes --no-wait -o none
    fi
}

SUMMARY="$LOG_ROOT/summary-$RUN_STAMP.txt"
mkdir -p "$LOG_ROOT"
if [[ ${#DISTROS[@]} -eq 1 ]]; then
    ( test_distro "${DISTROS[0]}" )
    rc=$?
    grep -E "^${DISTROS[0]} (PASS|FAIL)" "$LOG_ROOT/${DISTROS[0]}/$RUN_STAMP/harness.log" | tail -1 > "$SUMMARY"
    exit $rc
fi

declare -A PIDS
for d in "${DISTROS[@]}"; do
    test_distro "$d" > /dev/null 2>&1 &
    PIDS[$d]=$!
    echo "started $d (pid ${PIDS[$d]}), log: $LOG_ROOT/$d/$RUN_STAMP/harness.log"
done
fails=0
for d in "${DISTROS[@]}"; do
    wait "${PIDS[$d]}" || fails=$((fails + 1))
    grep -E "^$d (PASS|FAIL)" "$LOG_ROOT/$d/$RUN_STAMP/harness.log" | tail -1 | tee -a "$SUMMARY"
done
echo "summary: $SUMMARY ($fails failed)"
[[ $fails -eq 0 ]]
