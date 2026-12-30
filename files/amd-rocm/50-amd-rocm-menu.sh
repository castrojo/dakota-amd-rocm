#!/usr/bin/env bash
# Ensure "AMD ROCm Documentation" (slot 22) is registered in the user's
# GNOME Custom Command Menu when the amd-rocm sysext is merged.
set -euo pipefail
if [ -x /usr/libexec/amd-rocm-menu ] && [ -r /usr/share/doc/amd-rocm/index.html ]; then
  /usr/libexec/amd-rocm-menu install
fi
