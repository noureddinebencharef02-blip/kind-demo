#!/usr/bin/env bash
# Installs kind + kubectl if they are missing, then creates the cluster.
# Works on Linux, macOS and Windows (WSL2).
set -euo pipefail

CLUSTER_NAME="nour-cluster"
MIN_KIND="0.33.0" # older versions use old Kubernetes images that can fail to start
cd "$(dirname "$0")"

step() { printf '\n\033[1;36m==> %s\033[0m\n' "$1"; }
ok()   { printf '\033[1;32m  ✔ %s\033[0m\n' "$1"; }
fail() { printf '\033[1;31m  ✘ %s\033[0m\n' "$1" >&2; exit 1; }

# Detect the system
OS=$(uname -s | tr '[:upper:]' '[:lower:]')
case "$(uname -m)" in
  x86_64)        ARCH=amd64 ;;
  arm64|aarch64) ARCH=arm64 ;;
  *) fail "Unsupported CPU: $(uname -m)" ;;
esac

# Download a binary and put it in /usr/local/bin
install_bin() {
  local name=$1 url=$2 tmp
  tmp=$(mktemp)
  curl -fsSL -o "$tmp" "$url"
  chmod 755 "$tmp"
  sudo mkdir -p /usr/local/bin
  sudo mv "$tmp" "/usr/local/bin/$name"
}

step "1/5 Checking Docker"
command -v docker >/dev/null || fail "Docker is not installed"
docker info >/dev/null 2>&1 || fail "Docker is not running (or needs sudo)"
ok "Docker is running"

step "2/5 Checking kind"
kind_is_recent() {
  command -v kind >/dev/null || return 1
  local current
  current=$(kind version | awk '{print $2}' | tr -d v)
  [ "$(printf '%s\n' "$MIN_KIND" "$current" | sort -V | head -n1)" = "$MIN_KIND" ]
}
if ! kind_is_recent; then
  install_bin kind "https://github.com/kubernetes-sigs/kind/releases/latest/download/kind-${OS}-${ARCH}"
  hash -r
  kind_is_recent || fail "An old kind is still used first: $(command -v kind). Remove it and run again"
fi
ok "$(kind version)"

step "3/5 Checking kubectl"
if ! command -v kubectl >/dev/null; then
  VERSION=$(curl -fsSL https://dl.k8s.io/release/stable.txt)
  install_bin kubectl "https://dl.k8s.io/release/${VERSION}/bin/${OS}/${ARCH}/kubectl"
fi
ok "kubectl is ready"

step "4/5 Checking inotify limits"
# Every kind node uses inotify watchers from one limit shared with the host.
# When it runs out, containerd and the kubelet fail with "too many open files"
# and kubeadm reports "connection refused" on port 6443.
# https://kind.sigs.k8s.io/docs/user/known-issues/#pod-errors-due-to-too-many-open-files
SYSCTL_FILE=/etc/sysctl.d/99-kind-inotify.conf
raise_limit() {
  local key=$1 min=$2 current
  current=$(cat "/proc/sys/${key//.//}")
  [ "$current" -ge "$min" ] && return 0
  echo "  $key: $current -> $min (needs sudo)"
  sudo sysctl -w "$key=$min" >/dev/null || fail "Could not raise $key"
  # Keep the value after a reboot
  echo "$key = $min" | sudo tee -a "$SYSCTL_FILE" >/dev/null || fail "Could not write $SYSCTL_FILE"
}
if [ "$OS" = linux ]; then
  raise_limit fs.inotify.max_user_instances 512
  raise_limit fs.inotify.max_user_watches 524288
fi
ok "inotify limits are high enough"

step "5/5 Creating the cluster"
if grep -qx "$CLUSTER_NAME" <<< "$(kind get clusters 2>/dev/null)"; then
  ok "Cluster '$CLUSTER_NAME' already exists"
else
  kind create cluster --name "$CLUSTER_NAME" --config kind-config.yaml --wait 120s
fi

kubectl --context "kind-${CLUSTER_NAME}" get nodes
ok "Cluster is ready"
