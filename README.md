# AMD ROCm Dakota Sysext

Standalone signed `systemd-sysext` (EROFS + `dm-verity` DDI) bringing the AMD ROCm 7.2.4 compute runtime and workstation tooling to stock **Project Bluefin Dakota** (`x86_64`).

Uses official SHA-256-pinned AMD ROCm `.deb` packages, `amd-container-toolkit`, headless `lactd` (pair with the Flathub LACT GUI Flatpak if desired), and `amdgpu_top`, plus tiny `clinfo` and `lshw` compiles.

## Quickstart

```bash
git clone https://github.com/castrojo/dakota-amd-rocm.git
cd dakota-amd-rocm
just install
```

What `just install` does:
1. Installs the `dm-verity` certificate to `/etc/verity.d/` and idempotently appends the OpenPGP metadata key to `/etc/systemd/import-pubring.pgp` (preserving any existing sysext keys).
2. Installs `sysupdate.amd-rocm.component` and `50-amd-rocm.transfer`.
3. Downloads, verifies, and merges the latest signed `amd-rocm` DDI via `systemd-sysupdate` and `systemd-sysext --image-policy=root=signed refresh`.
4. Applies post-merge host refreshes (`systemd-sysusers`, `systemd-tmpfiles`, `udevadm`, `ldconfig`).
5. Enables and starts `lactd.service` and `amd-ctk-cdi.service`, plus adds a `systemd-sysext.service.d/50-amd-rocm.conf` drop-in so they start automatically after sysext merge on every reboot.

For the optional LACT graphical app:
```bash
flatpak install flathub io.github.ilya_zlobintsev.LACT
```

To enable automatic signed updates:
```bash
sudo systemctl enable --now systemd-sysupdate-update.timer
```

## Uninstall

```bash
just uninstall
```

## What's Inside

- **ROCm 7.2.4 runtime:** `libamd_comgr`, `libamdhip64`, `libhsa-runtime64`, `libamdocl64`, `rocm-device-libs` bitcode, `rocminfo`, `rocm_agent_enumerator`, `amdocl64.icd`
- **Container & GPU tooling:** `amd-ctk`, `amd-container-runtime`, `amd-smi`, `amdgpu_top`, headless `lact` (`lactd.service`), `clinfo`, `lshw`
- **Host integration (folded into `/usr`):** `systemd` units + preset, polkit policy, `71-amd-rocm-kfd.rules`, `60-amd-rocm.conf` (`DEVICE_LIB_PATH`), and `tmpfiles.d` `C` rule for `/etc/security/limits.d/99-amd-rocm-limits.conf`

## Automated Updates

`.github/workflows/release.yml` runs daily at 08:00 UTC to track:
- Latest green `projectbluefin/dakota` `testing` build (junctions, plugins, patch queues)
- Latest ROCm APT release on `repo.radeon.com`
- Latest `amd-container-toolkit`, `lact-headless`, and `amdgpu_top`
