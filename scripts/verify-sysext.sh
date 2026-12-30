#!/usr/bin/env bash
set -euo pipefail

RAW_IMAGE="${1:?Usage: verify-sysext.sh <path/to/amd-rocm-*.raw> [verity.crt]}"
VERITY_CERT="${2:-}"

if [ ! -f "$RAW_IMAGE" ]; then
  echo "Image not found: $RAW_IMAGE" >&2
  exit 1
fi

echo "Validating DDI: $RAW_IMAGE"
systemd-dissect --validate "$RAW_IMAGE"

GPT_JSON="$(sfdisk -J "$RAW_IMAGE")"
if ! grep -qE '"name":\s*"root-' <<< "$GPT_JSON"; then
  echo "ERROR: Expected root partition in GPT table" >&2
  exit 1
fi
if ! grep -qE '"name":\s*"root-.*-verity"' <<< "$GPT_JSON"; then
  echo "ERROR: Expected root-*-verity partition in GPT table" >&2
  exit 1
fi
if [ -n "$VERITY_CERT" ]; then
  if ! grep -qE '"name":\s*"root-.*-verity-sig"' <<< "$GPT_JSON"; then
    echo "ERROR: Expected root-*-verity-sig partition in signed image" >&2
    exit 1
  fi
  if [ ! -f "$VERITY_CERT" ]; then
    echo "ERROR: Verity certificate not found: $VERITY_CERT" >&2
    exit 1
  fi
fi

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

read -r SECTOR_SIZE ROOT_START ROOT_SIZE < <(
  python3 -c '
import json, re, sys
data = json.load(sys.stdin)["partitiontable"]
ss = data["sectorsize"]
for p in data["partitions"]:
    if re.match(r"^root-(?!.*-verity)", p.get("name", "")):
        print(ss, p["start"], p["size"])
        sys.exit(0)
sys.exit(1)
' <<< "$GPT_JSON"
)

dd if="$RAW_IMAGE" of="$TMP_DIR/root.erofs" bs="$SECTOR_SIZE" skip="$ROOT_START" count="$ROOT_SIZE" status=none
fsck.erofs --extract="$TMP_DIR/root" "$TMP_DIR/root.erofs" >/dev/null

LIST_OUT="$(cd "$TMP_DIR/root" && find . -mindepth 1 | sed 's|^\.||')"

for forbidden in \
  '^/usr/sbin(/|$)' \
  '^/etc(/|$)' \
  '^/usr/lib/os-release$' \
  '^/usr/share/glib-2\.0/schemas(/|$)'
do
  if grep -qE "$forbidden" <<< "$LIST_OUT"; then
    echo "ERROR: Image contains forbidden path matching '$forbidden'" >&2
    exit 1
  fi
done

for required in \
  '^/usr/bin/amd-ctk$' \
  '^/usr/bin/amd-container-runtime$' \
  '^/usr/bin/amd-rocm-status$' \
  '^/usr/bin/amd-smi$' \
  '^/usr/bin/amdgpu_top$' \
  '^/usr/bin/lact$' \
  '^/usr/bin/lshw$' \
  '^/usr/bin/rocminfo$' \
  '^/usr/bin/rocm_agent_enumerator$' \
  '^/usr/bin/clinfo$' \
  '^/usr/lib/x86_64-linux-gnu/libamd_comgr\.so' \
  '^/usr/lib/x86_64-linux-gnu/libamdhip64\.so' \
  '^/usr/lib/x86_64-linux-gnu/libhiprtc\.so' \
  '^/usr/lib/x86_64-linux-gnu/libhiprtc-builtins\.so' \
  '^/usr/lib/x86_64-linux-gnu/libhsa-runtime64\.so' \
  '^/usr/lib/x86_64-linux-gnu/libamdocl64\.so' \
  '^/usr/lib/x86_64-linux-gnu/librocprofiler-register\.so' \
  '^/usr/lib/x86_64-linux-gnu/libdrm_amdgpu\.so' \
  '^/usr/lib/x86_64-linux-gnu/libamd_smi\.so' \
  '^/usr/lib/x86_64-linux-gnu/GL/default/OpenCL/vendors/amdocl64\.icd$' \
  '^/usr/lib/systemd/system/amd-ctk-cdi\.service$' \
  '^/usr/lib/systemd/system/lactd\.service$' \
  '^/usr/lib/systemd/system-preset/80-amd-rocm\.preset$' \
  '^/usr/lib/udev/rules\.d/71-amd-rocm-kfd\.rules$' \
  '^/usr/lib/tmpfiles\.d/amd-rocm\.conf$' \
  '^/usr/lib/environment\.d/60-amd-rocm\.conf$' \
  '^/usr/share/amd-rocm/99-amd-rocm-limits\.conf$' \
  '^/usr/share/amd-rocm/quadlets/amd-device-metrics-exporter\.container$' \
  '^/usr/share/ublue-os/homebrew/preinstall\.d/amd-rocm\.Brewfile$' \
  '^/usr/share/doc/amd-rocm/index\.html$' \
  '^/usr/share/doc/amd-rocm/runbooks/01-overview\.md$' \
  '^/usr/share/doc/amd-rocm/runbooks/workloads/00-workload-catalog\.md$' \
  '^/usr/libexec/amd-rocm-menu$' \
  '^/usr/share/ublue-os/user-setup\.hooks\.d/50-amd-rocm-menu\.sh$' \
  '^/usr/lib/systemd/user/amd-rocm-menu\.service$' \
  '^/usr/lib/systemd/user/graphical-session\.target\.wants/amd-rocm-menu\.service$' \
  '^/usr/lib/extension-release\.d/extension-release\.amd-rocm$'
do
  if ! grep -qE "$required" <<< "$LIST_OUT"; then
    echo "ERROR: Missing expected path matching '$required' in $RAW_IMAGE" >&2
    exit 1
  fi
done

EXT_REL="$TMP_DIR/root/usr/lib/extension-release.d/extension-release.amd-rocm"
for forbidden_key in '^IMAGE_ID=' '^IMAGE_VERSION='; do
  if grep -qE "$forbidden_key" "$EXT_REL"; then
    echo "ERROR: extension-release.amd-rocm must not contain '$forbidden_key' (matches host os-release)" >&2
    exit 1
  fi
done
for key in \
  '^SYSEXT_SCOPE=system$' \
  '^EXTENSION_RELOAD_MANAGER=1$' \
  '^SYSEXT_ID=amd-rocm$' \
  '^SYSEXT_VERSION_ID=' \
  '^ARCHITECTURE='
do
  if ! grep -qE "$key" "$EXT_REL"; then
    echo "ERROR: extension-release.amd-rocm missing '$key'" >&2
    exit 1
  fi
done

if [ -n "$VERITY_CERT" ]; then
  read -r VERITY_START _ < <(
    python3 -c '
import json, re, sys
data = json.load(sys.stdin)["partitiontable"]
for p in data["partitions"]:
    if re.match(r"^root-.*-verity$", p.get("name", "")):
        print(p["start"], p["size"])
        sys.exit(0)
sys.exit(1)
' <<< "$GPT_JSON"
  )
  read -r SIG_START SIG_SIZE < <(
    python3 -c '
import json, re, sys
data = json.load(sys.stdin)["partitiontable"]
for p in data["partitions"]:
    if re.match(r"^root-.*-verity-sig$", p.get("name", "")):
        print(p["start"], p["size"])
        sys.exit(0)
sys.exit(1)
' <<< "$GPT_JSON"
  )
  dd if="$RAW_IMAGE" of="$TMP_DIR/sig.raw" bs="$SECTOR_SIZE" skip="$SIG_START" count="$SIG_SIZE" status=none
  python3 -c '
import base64, json, sys
raw = open(sys.argv[1], "rb").read().rstrip(b"\x00")
obj = json.loads(raw)
open(sys.argv[2], "wb").write(base64.b64decode(obj["signature"], validate=True))
open(sys.argv[3], "wb").write(obj["rootHash"].encode("ascii"))
' "$TMP_DIR/sig.raw" "$TMP_DIR/sig.der" "$TMP_DIR/roothash.txt"
  if ! openssl cms -verify -binary -inform DER -in "$TMP_DIR/sig.der" \
      -nointern -certfile "$VERITY_CERT" -CAfile "$VERITY_CERT" \
      -no-CApath -no-CAstore -purpose any \
      -content "$TMP_DIR/roothash.txt" -out /dev/null 2>/dev/null; then
    echo "ERROR: dm-verity CMS signature verification failed against $VERITY_CERT" >&2
    exit 1
  fi
  if command -v veritysetup >/dev/null 2>&1; then
    HASH_OFFSET=$((VERITY_START * SECTOR_SIZE))
    ROOT_HASH="$(cat "$TMP_DIR/roothash.txt")"
    veritysetup verify --hash-offset="$HASH_OFFSET" "$TMP_DIR/root.erofs" "$RAW_IMAGE" "$ROOT_HASH"
  fi
fi

echo "All amd-rocm sysext layout and verity checks passed."
