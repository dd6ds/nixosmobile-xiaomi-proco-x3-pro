#!/usr/bin/env bash
#
# Regenerates device/xiaomi-vayu/kernel/config.aarch64 from
#   config-sm8150.aarch64 + vayu.config + nixos.config
# on the patched kernel source, normalized with the aarch64 GCC from nixpkgs
# (the same compiler Mobile NixOS builds with).
#
#   scripts/make-kernel-config.sh            # needs Nix, or:
#   scripts/make-kernel-config.sh --docker
#
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
K="$HERE/device/xiaomi-vayu/kernel"
PKGS="pkgsCross.aarch64-multiplatform.stdenv.cc gnumake flex bison perl bc curl gnutar gzip patch python3"

if [[ "${1:-}" == --docker ]]; then
  exec docker run --rm -v "$HERE:/work" -w /work -v nixosmobile-nix-store:/nix \
    -e NIX_CONFIG=$'experimental-features = nix-command flakes\nsandbox = false' \
    docker.io/nixos/nix:latest \
    sh -c "nix-shell -I nixpkgs=channel:nixos-unstable -p $PKGS --run 'bash scripts/make-kernel-config.sh --inside'"
fi
if [[ "${1:-}" != --inside ]]; then
  exec nix-shell -p $PKGS --run "bash $0 --inside"
fi

url=$(sed -n 's/^ *url = "\(.*\)";/\1/p' "$K/default.nix" | head -1)
sha=$(sed -n 's/^ *sha512 = "\(.*\)";/\1/p' "$K/default.nix" | head -1)
tag=$(sed -n 's/^ *tag = "\(.*\)";/\1/p' "$K/default.nix" | head -1)
url=${url//\$\{tag\}/$tag}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
if [[ -n "${KERNEL_TARBALL:-}" ]]; then cp "$KERNEL_TARBALL" "$tmp/src.tar.gz"
else echo "==> Fetching $url"; curl -fsSL -o "$tmp/src.tar.gz" "$url"; fi
echo "$sha  $tmp/src.tar.gz" | sha512sum -c --quiet
mkdir "$tmp/linux" && tar xzf "$tmp/src.tar.gz" -C "$tmp/linux" --strip-components=1
cd "$tmp/linux"
for p in "$K"/patches/*.patch; do patch -p1 -s --forward --no-backup-if-mismatch < "$p"; done

M=(make ARCH=arm64 CROSS_COMPILE=aarch64-unknown-linux-gnu-)
cp "$K/config-sm8150.aarch64" .config
ARCH=arm64 ./scripts/kconfig/merge_config.sh -m .config "$K/vayu.config" "$K/nixos.config" >/dev/null
"${M[@]}" olddefconfig >/dev/null

# Every option of the fragments must survive olddefconfig
# (later fragments override earlier ones, like merge_config.sh)
bad=0
declare -A want=()
for f in "$K/vayu.config" "$K/nixos.config"; do
  while IFS= read -r line; do
    [[ "$line" =~ ^CONFIG_([A-Z0-9_]+)=(.*)$ ]] && want[${BASH_REMATCH[1]}]=${BASH_REMATCH[2]}
  done < "$f"
done
for o in "${!want[@]}"; do
  v=${want[$o]}
  got=$(grep -E "^CONFIG_$o=" .config | cut -d= -f2- || true)
  if [[ "$got" != "$v" ]]; then echo "  MISMATCH CONFIG_$o: want $v, got ${got:-unset}"; bad=1; fi
done
cp .config "$K/config.aarch64"
echo "==> Wrote $K/config.aarch64"
[[ $bad -eq 0 ]] || echo "WARNING: some options could not be set (dependencies), see above"
