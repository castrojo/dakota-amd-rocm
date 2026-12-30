#!/usr/bin/env bash
# Run INSIDE a real Project Bluefin Dakota container to verify ABI compatibility,
# zero /usr file collisions, shared library loading, and runtime smoke tests.
set -euo pipefail

STAGE_DIR="${1:?Usage: verify-dakota-abi.sh <stage-dir>}"
if [ ! -d "$STAGE_DIR/usr" ]; then
  echo "ERROR: $STAGE_DIR/usr does not exist" >&2
  exit 1
fi

ARCH="$(uname -m)"
GNU_ARCH="${ARCH}-linux-gnu"
export LD_LIBRARY_PATH="$STAGE_DIR/usr/lib/${GNU_ARCH}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"

echo "=== Host OS ==="
cat /usr/lib/os-release

echo "=== Checking for forbidden paths ==="
for forbidden in "$STAGE_DIR/etc" "$STAGE_DIR/usr/sbin" "$STAGE_DIR/usr/lib/os-release" "$STAGE_DIR/usr/share/glib-2.0/schemas"; do
  if [ -e "$forbidden" ]; then
    echo "ERROR: Forbidden path in stage: $forbidden" >&2
    exit 1
  fi
done

echo "=== Checking for /usr file collisions against Dakota ==="
collisions=0
while IFS= read -r -d '' file; do
  rel="${file#"$STAGE_DIR"}"
  if [ -e "$rel" ] || [ -L "$rel" ]; then
    echo "COLLISION: $rel already exists in Dakota!" >&2
    collisions=$((collisions + 1))
  fi
done < <(find "$STAGE_DIR/usr" \( -type f -o -type l \) -print0)
if [ "$collisions" -gt 0 ]; then
  echo "ERROR: Found $collisions file collisions with Dakota /usr" >&2
  exit 1
fi
echo "Zero /usr file collisions."

echo "=== Dakota libdrm layout ==="
find /usr/lib -name 'libdrm*' 2>/dev/null || true

echo "=== Checking ldd for all ELF binaries and shared libraries ==="
missing=0
while IFS= read -r -d '' obj; do
  if [ "$(od -An -tx1 -N4 "$obj" 2>/dev/null | tr -d ' \n')" = "7f454c46" ]; then
    if out="$(ldd "$obj" 2>&1)"; then
      if grep -q 'not found' <<< "$out"; then
        echo "MISSING LIB in $obj:" >&2
        grep 'not found' <<< "$out" >&2
        missing=$((missing + 1))
      fi
    elif grep -qE 'not a dynamic executable|statically linked' <<< "$out"; then
      echo "SKIP static ELF: $obj"
    else
      echo "ldd failed for $obj: $out" >&2
      missing=$((missing + 1))
    fi
  fi
done < <(find "$STAGE_DIR/usr/bin" "$STAGE_DIR/usr/lib/${GNU_ARCH}" -maxdepth 1 -type f -print0 2>/dev/null)
if [ "$missing" -gt 0 ]; then
  echo "ERROR: $missing ELF objects have unresolved shared libraries on Dakota" >&2
  exit 1
fi
echo "All ELF binaries and shared libraries resolve cleanly against Dakota + bundled sysext libs."

echo "=== Smoke-testing standalone CLI binaries ==="
"$STAGE_DIR/usr/bin/amd-ctk" version
"$STAGE_DIR/usr/bin/amdgpu_top" --version || true
"$STAGE_DIR/usr/bin/lact" --help >/dev/null
"$STAGE_DIR/usr/bin/lshw" -version || true
"$STAGE_DIR/usr/bin/clinfo" --version || true

echo "=== Checking host integration files (units, preset, udev, tmpfiles, env, limits) ==="
test -f "$STAGE_DIR/usr/lib/systemd/system/amd-ctk-cdi.service"
test -f "$STAGE_DIR/usr/lib/systemd/system/lactd.service"
test -f "$STAGE_DIR/usr/lib/systemd/system-preset/80-amd-rocm.preset"
test -f "$STAGE_DIR/usr/lib/udev/rules.d/71-amd-rocm-kfd.rules"
test -f "$STAGE_DIR/usr/lib/tmpfiles.d/amd-rocm.conf"
test -f "$STAGE_DIR/usr/lib/environment.d/60-amd-rocm.conf"
test -f "$STAGE_DIR/usr/bin/amd-rocm-status"
test -f "$STAGE_DIR/usr/share/amd-rocm/99-amd-rocm-limits.conf"
test -f "$STAGE_DIR/usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container"
test -f "$STAGE_DIR/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile"
test -f "$STAGE_DIR/usr/share/doc/amd-rocm/index.html"
test -f "$STAGE_DIR/usr/share/doc/amd-rocm/runbooks/01-overview.md"
test -f "$STAGE_DIR/usr/share/doc/amd-rocm/runbooks/workloads/00-workload-catalog.md"
test -f "$STAGE_DIR/usr/lib/x86_64-linux-gnu/GL/default/OpenCL/vendors/amdocl64.icd"
test -x "$STAGE_DIR/usr/libexec/amd-rocm-menu"
test -x "$STAGE_DIR/usr/share/ublue-os/user-setup.hooks.d/50-amd-rocm-menu.sh"
test -f "$STAGE_DIR/usr/lib/systemd/user/amd-rocm-menu.service"
test -L "$STAGE_DIR/usr/lib/systemd/user/graphical-session.target.wants/amd-rocm-menu.service"
echo "Dakota ABI verification passed."
