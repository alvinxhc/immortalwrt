#!/usr/bin/env bash
# Expand config.seed into a full .config for the build:
#   base target -> defconfig -> image params + packages -> defconfig
#   -> auto-add luci-i18n-*-zh-cn for every enabled luci-app -> defconfig
#   -> verify nothing was silently dropped by defconfig
set -euo pipefail
cd "$(dirname "$0")/../.."

SEED=config.seed
TMP="${RUNNER_TEMP:-/tmp}"
[ -f "$SEED" ] || { echo "ERROR: $SEED not found"; exit 1; }
mkdir -p "$TMP"

# 1) target first, so defconfig knows the subtarget before packages are expanded
grep -E '^CONFIG_TARGET_' "$SEED" > .config
make defconfig >/dev/null

# 2) image params + requested packages (everything except CONFIG_TARGET_* lines, comments kept)
grep -vE '^CONFIG_TARGET_' "$SEED" >> .config
grep -E '^CONFIG_PACKAGE_[A-Za-z0-9_.+-]+=y$' "$SEED" \
  | sed 's/^CONFIG_PACKAGE_//; s/=y$//' | sort -u > "$TMP/requested.txt"
make defconfig >/dev/null

# 3) zh-cn i18n for every enabled luci-app (feeds/luci + feeds/nikki + feeds/momo)
{
  echo "CONFIG_PACKAGE_luci-i18n-base-zh-cn=y"
  for app in $(grep -E '^CONFIG_PACKAGE_luci-app-[A-Za-z0-9_-]+=y$' .config | sed 's/^CONFIG_PACKAGE_//; s/=y$//'); do
    if [ -d "feeds/luci/applications/$app/po/zh_Hans" ] || [ -d "feeds/luci/applications/$app/po/zh-cn" ] \
       || [ -d "feeds/nikki/$app/po/zh_Hans" ] || [ -d "feeds/nikki/$app/po/zh-cn" ] \
       || [ -d "feeds/momo/$app/po/zh_Hans" ] || [ -d "feeds/momo/$app/po/zh-cn" ]; then
      echo "CONFIG_PACKAGE_luci-i18n-${app#luci-app-}-zh-cn=y"
    fi
  done
} >> .config
make defconfig >/dev/null

# 4) verify requested packages survived (defconfig drops unknown symbols silently)
miss=0
while IFS= read -r pkg; do
  [ -n "$pkg" ] || continue
  if ! grep -qxF "CONFIG_PACKAGE_${pkg}=y" .config; then
    echo "DROPPED $pkg"
    miss=$((miss + 1))
  fi
done < "$TMP/requested.txt"
echo "requested=$(wc -l < "$TMP/requested.txt") dropped=$miss"
if [ "$miss" -gt 0 ]; then
  echo "ERROR: requested packages missing from .config (not in tree/feeds, or symbol renamed)"
  exit 1
fi

# 5) verify image settings took effect
for sym in \
  "CONFIG_TARGET_x86=y" \
  "CONFIG_TARGET_x86_64=y" \
  "CONFIG_TARGET_KERNEL_PARTSIZE=32" \
  "CONFIG_TARGET_ROOTFS_PARTSIZE=512" \
  "CONFIG_TARGET_ROOTFS_SQUASHFS=y" \
  "# CONFIG_TARGET_ROOTFS_EXT4FS is not set" \
  "CONFIG_TARGET_IMAGES_GZIP=y" \
  "CONFIG_VDI_IMAGES=y"; do
  grep -qxF "$sym" .config || { echo "ERROR: image setting did not take: $sym"; exit 1; }
done

# 25.12 的 x86/64 没有 Profile/Generic 这种符号（改成 Device/generic），所以不查
# CONFIG_TARGET_x86_64_Generic，只把实际存在的 target/profile/device 行打出来确认。
echo "===== target/profile lines ====="
grep -E '^CONFIG_TARGET_(x86|PROFILE|DEVICE|BOARD|SUBTARGET)' .config || true

echo "===== key packages ====="
grep -E '^CONFIG_PACKAGE_(luci-app-nikki|nikki|mihomo-meta|momo|luci-app-momo|luci-app-homeproxy|luci-app-openclash|docker|samba4-server|dnsmasq-full)=' .config || true
echo "CONFIG_PACKAGE_*=y total : $(grep -cE '^CONFIG_PACKAGE_[^=]+=y$' .config)"
echo "luci-i18n-*-zh-cn       : $(grep -cE '^CONFIG_PACKAGE_luci-i18n-[^=]+-zh-cn=y$' .config)"
echo "luci-app-*              : $(grep -cE '^CONFIG_PACKAGE_luci-app-[^=]+=y$' .config)"
