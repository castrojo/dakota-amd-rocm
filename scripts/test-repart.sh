#!/usr/bin/env bash
# Ephemeral dm-verity packaging smoke test (run in CI or container, never localhost).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p \
  "$tmp/stage/usr/bin" \
  "$tmp/stage/usr/lib/x86_64-linux-gnu/GL/default/OpenCL/vendors" \
  "$tmp/stage/usr/lib/systemd/system" \
  "$tmp/stage/usr/lib/systemd/system-preset" \
  "$tmp/stage/usr/lib/udev/rules.d" \
  "$tmp/stage/usr/lib/tmpfiles.d" \
  "$tmp/stage/usr/lib/environment.d" \
  "$tmp/stage/usr/lib/extension-release.d" \
  "$tmp/stage/usr/share/amd-rocm/quadlets" \
  "$tmp/stage/usr/share/ublue-os/homebrew/preinstall.d"

for f in amd-ctk amd-container-runtime amd-smi amdgpu_top lact lshw rocminfo rocm_agent_enumerator clinfo; do
  printf '#!/bin/sh\n' > "$tmp/stage/usr/bin/$f"
  chmod 0755 "$tmp/stage/usr/bin/$f"
done

install -Dm755 files/amd-rocm/amd-rocm-status "$tmp/stage/usr/bin/amd-rocm-status"

for lib in libamd_comgr.so.3 libamdhip64.so.7 libhiprtc.so.7 libhiprtc-builtins.so.7 libhsa-runtime64.so.1 libamdocl64.so.7 librocprofiler-register.so.0 libdrm_amdgpu.so.1 libamd_smi.so.26; do
  touch "$tmp/stage/usr/lib/x86_64-linux-gnu/$lib"
done

cp files/amd-rocm/amdocl64.icd "$tmp/stage/usr/lib/x86_64-linux-gnu/GL/default/OpenCL/vendors/amdocl64.icd"
cp files/amd-rocm/amd-ctk-cdi.service "$tmp/stage/usr/lib/systemd/system/amd-ctk-cdi.service"
cp files/amd-rocm/lactd.service "$tmp/stage/usr/lib/systemd/system/lactd.service"
cp files/amd-rocm/80-amd-rocm.preset "$tmp/stage/usr/lib/systemd/system-preset/80-amd-rocm.preset"
cp files/amd-rocm/71-amd-rocm-kfd.rules "$tmp/stage/usr/lib/udev/rules.d/71-amd-rocm-kfd.rules"
cp files/amd-rocm/amd-rocm.tmpfiles.conf "$tmp/stage/usr/lib/tmpfiles.d/amd-rocm.conf"
cp files/amd-rocm/60-amd-rocm.conf "$tmp/stage/usr/lib/environment.d/60-amd-rocm.conf"
cp files/amd-rocm/99-amd-rocm-limits.conf "$tmp/stage/usr/share/amd-rocm/99-amd-rocm-limits.conf"
install -Dm644 files/amd-rocm/amd-device-metrics-exporter.container \
  "$tmp/stage/usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container"
install -Dm644 files/amd-rocm/amd-rocm.Brewfile \
  "$tmp/stage/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile"
install -Dm755 scripts/menu-entry.sh "$tmp/stage/usr/libexec/amd-rocm-menu"
install -Dm755 files/amd-rocm/50-amd-rocm-menu.sh "$tmp/stage/usr/share/ublue-os/user-setup.hooks.d/50-amd-rocm-menu.sh"
install -Dm644 files/amd-rocm/amd-rocm-menu.service "$tmp/stage/usr/lib/systemd/user/amd-rocm-menu.service"
mkdir -p "$tmp/stage/usr/lib/systemd/user/graphical-session.target.wants"
ln -sf ../amd-rocm-menu.service "$tmp/stage/usr/lib/systemd/user/graphical-session.target.wants/amd-rocm-menu.service"

python3 scripts/build-docs.py --docs-dir docs --version v0.0.0 \
  --output "$tmp/stage/usr/share/doc/amd-rocm/index.html"
install -d -m 0755 "$tmp/stage/usr/share/doc/amd-rocm/runbooks/workloads"
install -m 0644 docs/*.md "$tmp/stage/usr/share/doc/amd-rocm/runbooks/"
install -m 0644 docs/workloads/*.md "$tmp/stage/usr/share/doc/amd-rocm/runbooks/workloads/"

printf 'ID=_any\nARCHITECTURE=x86-64\nSYSEXT_SCOPE=system\nSYSEXT_ID=amd-rocm\nSYSEXT_VERSION_ID=0.0.0\nEXTENSION_RELOAD_MANAGER=1\n' \
  > "$tmp/stage/usr/lib/extension-release.d/extension-release.amd-rocm"

openssl req -x509 -newkey rsa:3072 -sha256 -days 1 -nodes \
  -subj '/CN=CI Test Verity' -keyout "$tmp/test.key" -out "$tmp/test.crt" 2>/dev/null

ROCM_SYSEXT_VERSION=v0.0.0 TARGET_ARCH=x86-64 STAGE_DIR="$tmp/stage" OUT_DIR="$tmp/out" \
  OUT_RAW="$tmp/out/amd-rocm-0.0.0-x86-64.raw" \
  VERITY_SIGNING_KEY="$tmp/test.key" VERITY_SIGNING_CERT="$tmp/test.crt" \
  ./scripts/pack-sysext.sh

./scripts/verify-sysext.sh "$tmp/out/amd-rocm-0.0.0-x86-64.raw" "$tmp/test.crt"
