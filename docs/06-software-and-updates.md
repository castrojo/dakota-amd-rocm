---
title: Software & Updates
section: Operations & Reference
description: "Updating and rolling back bootc, amd-rocm sysext, Homebrew CLIs, Flatpaks, firmware, and air-gapped transfers."
order: 31
runme:
  version: v3
skipPrompts: true
---

# Software & Updates

| Layer | Tool | Command |
| --- | --- | --- |
| **Host OS & `amdgpu` kernel driver** | `bootc` | `sudo bootc upgrade` / `sudo bootc rollback` |
| **AMD ROCm sysext** | `updatectl` | `sudo updatectl update component:amd-rocm` |
| **CLI tools (`llmman`, `runme`)** | Homebrew | `/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile` |
| **GUI apps (LACT, Blender)** | Flatpak | `flatpak update` |
| **System firmware** | `fwupd` | `fwupdmgr refresh && fwupdmgr get-updates && fwupdmgr update` |

```bash {"name":"updates-check-brewfile","tag":"ci,updates","interactive":"false"}
bf=""
for candidate in \
  "${REPO_ROOT:-}/files/amd-rocm/amd-rocm.Brewfile" \
  "files/amd-rocm/amd-rocm.Brewfile" \
  "../files/amd-rocm/amd-rocm.Brewfile" \
  "../../files/amd-rocm/amd-rocm.Brewfile" \
  "/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile"; do
  if [ -n "$candidate" ] && [ -f "$candidate" ]; then
    bf="$candidate"
    break
  fi
done
test -n "$bf" || { echo "ERROR: amd-rocm.Brewfile not found" >&2; exit 1; }
grep -q 'llmman' "$bf"
grep -q 'runme' "$bf"
echo "Verified Brewfile: $bf"
cat "$bf"
```

## Host OS (`bootc`)

```bash {"name":"updates-bootc-status","tag":"sysext-smoke,updates","interactive":"false"}
command -v bootc >/dev/null && bootc status || echo "bootc not present in this environment"
```

```bash {"name":"updates-bootc-upgrade","tag":"updates","excludeFromRunAll":"true","interactive":"false"}
sudo bootc upgrade
# sudo bootc rollback
```

## Signed Sysext Updates & Rollback (`systemd-sysupdate`)

`just install` enables `systemd-sysupdate-update.timer` automatically (disabled on uninstall when no other `sysupdate` components remain).

```bash {"name":"updates-sysext-update","tag":"updates","excludeFromRunAll":"true","interactive":"false"}
updatectl list
sudo updatectl update component:amd-rocm
```

`InstancesMax=2` retains the previous `.raw` DDI inside `/var/lib/extensions/amd-rocm.raw.v/`. To roll back, remove the newer `.raw` file from that directory and refresh:

```bash {"name":"updates-sysext-rollback","tag":"updates","excludeFromRunAll":"true","interactive":"false"}
sudo systemd-sysext --image-policy=root=signed refresh
```

## Firmware

```bash {"name":"updates-fwupd","tag":"updates","excludeFromRunAll":"true","interactive":"false"}
fwupdmgr refresh
fwupdmgr get-updates
fwupdmgr update
```

## Outbound HTTPS (443) Endpoints

| Purpose | Hosts |
| --- | --- |
| **ROCm & Ecosystem Containers** | `registry-1.docker.io`, `auth.docker.io`, `ghcr.io`, `quay.io` |
| **Host OS & Sysext Releases** | `ghcr.io`, `github.com`, `objects.githubusercontent.com` |
| **Flatpak & Homebrew** | `flathub.org`, `dl.flathub.org`, `formulae.brew.sh` |
| **Model Weights** | `huggingface.co` |

## Air-Gapped Transfer

1. Mirror your Project Bluefin OCI image via `skopeo`.
2. Copy `amd-rocm-*.raw.zst`, `SHA256SUMS`, `SHA256SUMS.gpg`, and `amd-rocm-sysext-verity.crt`, verify with `gpgv`, decompress into `/var/lib/extensions/amd-rocm.raw.v/`, and run `sudo systemd-sysext --image-policy=root=signed refresh`.
3. Transfer container images via `skopeo copy` / `podman load` (see [Containers & Podman](03-containers-podman.md)).
