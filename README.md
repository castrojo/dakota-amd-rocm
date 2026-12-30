# dakota-amd-rocm

Standalone signed `systemd-sysext` (EROFS + `dm-verity` DDI) bringing the **AMD ROCm 7.2.4** compute runtime, container toolkit, and workstation tooling to stock **Project Bluefin** (`x86-64`).

Drop it onto an existing Project Bluefin system to get `rocminfo`, `rocm_agent_enumerator`, `amd-smi`, `amd-ctk`, `amdgpu_top`, headless `lactd`, `clinfo`, `lshw`, `amd-rocm-status`, an AMD Device Metrics Exporter Quadlet template, and integrated offline docs & Runme runbooks covering the entire upstream AMD ROCm 7.2.4 ecosystem — without touching `/etc` manually or rebasing your OS image.

## Contents

| Component | Version | Payload |
| --- | --- | --- |
| **ROCm 7.2.4 Runtime** | `7.2.4` | `libamd_comgr.so.3`, `libamdhip64.so.7`, `libhiprtc.so.7`, `libhiprtc-builtins.so.7`, `libhsa-runtime64.so.1`, `libamdocl64.so.7`, `librocprofiler-register.so.0`, `rocm-device-libs` bitcode, `rocminfo`, `rocm_agent_enumerator`, `amdocl64.icd` |
| **AMD SMI & Container Toolkit** | `26.2.2` / `1.4.0` | `amd-smi`, `libamd_smi.so.26`, `amd-ctk`, `amd-container-runtime` |
| **GPU Control & Telemetry** | `v0.10.2` / `v0.11.5` | Headless `lact` (`lactd.service` + polkit policy), `amdgpu_top`, `clinfo`, `lshw`, `amd-rocm-status` |
| **Prometheus Quadlet** | `v1.5.4` | `/usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container` (port `5000`) |
| **Local AI & Runbooks CLI** | `brew-preinstall` | `llmman` + `runme` via `/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile` |
| **Offline Docs & Runbooks** | `VERSION` | Self-contained searchable web guide (`/usr/share/doc/amd-rocm/index.html`) and Runme-executable Hero Workloads (`/usr/share/doc/amd-rocm/runbooks/`) |
| **Host Integration (folded into `/usr`)** | — | `systemd` units + preset, `71-amd-rocm-kfd.rules`, `60-amd-rocm.conf` (`DEVICE_LIB_PATH`), and `tmpfiles.d` `C` rule for `/etc/security/limits.d/99-amd-rocm-limits.conf` (`memlock unlimited`, `nofile 1048576`) |

Uses official SHA-256-pinned AMD ROCm `.deb` packages, `amd-container-toolkit`, `lact-headless`, and `amdgpu_top`, plus tiny `clinfo` and `lshw` compiles. Heavy ML stacks (PyTorch, vLLM, SGLang, AMD ATOM, Unsloth ROCm, Primus, MIGraphX, ONNX Runtime, JAX, `hipcc`, `rocprofv3`) run via live-verified rootless Podman + CDI containers documented in the offline guide.

## Quick Install

```bash
git clone https://github.com/castrojo/dakota-amd-rocm.git
cd dakota-amd-rocm
just install
```

`just install` handles everything automatically:
- Installs `amd-rocm-sysext-verity.crt` into `/etc/verity.d/` and idempotently appends the OpenPGP key to `/etc/systemd/import-pubring.pgp` (preserving any existing NVIDIA/Intel sysext keys).
- Configures `systemd-sysupdate`, downloads and verifies the signed DDI, enables `systemd-sysext.service` and `systemd-sysupdate-update.timer`, and merges with `--image-policy=root=signed`.
- Applies `systemd-sysusers`, `systemd-tmpfiles --create /usr/lib/tmpfiles.d/amd-rocm.conf`, `udevadm`, and `ldconfig`.
- Enables and starts `lactd.service` and `amd-ctk-cdi.service`, plus adds a `systemd-sysext.service.d/50-amd-rocm.conf` drop-in so they start automatically after sysext merge on every reboot.
- Runs `scripts/session-integrate.sh install`: pushes `DEVICE_LIB_PATH` and Homebrew `PATH` live, triggers `brew-preinstall` for `llmman` and `runme`, and adds **AMD ROCm Documentation** (slot `22`) right under **Documentation** in the GNOME command menu (coexisting cleanly with **NVidia Documentation** at slot `20` and **Intel oneAPI Documentation** at slot `21`).
- Runs `amd-rocm-status`.

Log out and back in once for `memlock unlimited` (GPU DMA memory pinning) to take effect.

For the optional LACT graphical app:

```bash
flatpak install flathub io.github.ilya_zlobintsev.LACT
```

Docs and Runme checks:

```bash
just docs
just docs-validate
just test-workloads          # runs tag=gpu-smoke
```

To remove:

```bash
just uninstall
```

## Manual Install (Without Cloning)

```bash
RELEASE_URL="https://github.com/castrojo/dakota-amd-rocm/releases/latest/download"
sudo install -d /etc/verity.d /etc/sysupdate.amd-rocm.d /etc/systemd

curl -fsSL "$RELEASE_URL/amd-rocm-sysext-verity.crt" | sudo tee /etc/verity.d/amd-rocm-sysext-verity.crt >/dev/null
if [ -f /etc/systemd/import-pubring.gpg ] && [ ! -f /etc/systemd/import-pubring.pgp ]; then
  KEYRING=/etc/systemd/import-pubring.gpg
else
  KEYRING=/etc/systemd/import-pubring.pgp
fi
curl -fsSL "$RELEASE_URL/amd-rocm-sysext-gpg.pgp" | sudo tee -a "$KEYRING" >/dev/null
curl -fsSL "$RELEASE_URL/sysupdate.amd-rocm.component" | sudo tee /etc/sysupdate.amd-rocm.component >/dev/null
curl -fsSL "$RELEASE_URL/50-amd-rocm.transfer" | sudo tee /etc/sysupdate.amd-rocm.d/50-amd-rocm.transfer >/dev/null

sudo /usr/lib/systemd/systemd-sysupdate --component=amd-rocm update
sudo systemctl enable --now systemd-sysext.service systemd-sysupdate-update.timer
sudo systemd-sysext --image-policy=root=signed refresh
sudo systemd-sysusers
sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/amd-rocm.conf
sudo udevadm control --reload-rules && sudo udevadm trigger
sudo ldconfig
sudo systemctl enable --now lactd.service
sudo systemctl enable amd-ctk-cdi.service
sudo systemctl start amd-ctk-cdi.service || true

sudo install -d /etc/systemd/system/systemd-sysext.service.d
sudo tee /etc/systemd/system/systemd-sysext.service.d/50-amd-rocm.conf >/dev/null <<'EOF'
[Service]
ExecStartPost=-/usr/bin/systemctl --no-block start lactd.service amd-ctk-cdi.service
EOF
sudo systemctl daemon-reload
amd-rocm-status
```

## Automatic Updates & Rollback

`just install` enables `systemd-sysupdate-update.timer` automatically (and `just uninstall` disables it if no other `sysupdate` components remain).

```bash
updatectl list
sudo updatectl update component:amd-rocm
```

`InstancesMax=2` keeps the previous `.raw` DDI inside `/var/lib/extensions/amd-rocm.raw.v/`. To roll back, delete the newer `.raw` file and run `sudo systemd-sysext --image-policy=root=signed refresh`.

## Architecture & Compatibility Notes

- **Zero `/etc`, zero `/usr/sbin`, zero host `IMAGE_ID`/`IMAGE_VERSION`:** follows systemd 262 DDI best practices (`extension-release.amd-rocm` uses `ID=_any`, `SYSEXT_ID`, `SYSEXT_VERSION_ID`, `SYSEXT_SCOPE=system`, `EXTENSION_RELOAD_MANAGER=1`).
- **Coexists with `dakota-nvidia-dgx` and `dakota-intel-oneapi`:** uses separate doc paths, Quadlet paths, Brewfile name, status CLI, and GNOME Custom Command Menu slot `22` (after NVIDIA slot `20` and Intel slot `21`).
- **`bootc` overlayfs stacking limit (`bootc-filesystem(7)`):** do not combine `systemd-sysext` with `bootc usr-overlay` at the same time.
- **Expected `dm-verity` kernel log message:** mounting a third-party signed sysext logs `verity: Root hash verification failed (-ENOKEY)`; `systemd-sysext` then verifies the signature against `/etc/verity.d/` and mounts the verified image.

## Build & Release

- **Automated daily updates (GitHub Actions):** [`.github/workflows/release.yml`](.github/workflows/release.yml) runs daily at `08:00 UTC` via [`scripts/update-sources.py`](scripts/update-sources.py) (`--follow-dakota --track-rocm`) to track `projectbluefin/dakota`'s latest green `testing` junctions, `repo.radeon.com` ROCm APT releases, `amd-container-toolkit`, `lact-headless`, and `amdgpu_top`.
- **Docs drift checks:** [`.github/workflows/docs-drift.yml`](.github/workflows/docs-drift.yml) runs weekly on Mondays at `06:00 UTC` to verify upstream Docker Hub/GHCR/Quay container manifests and Podman Quadlet syntax.
- **Local static lint only:** `just lint` (never run builds or `test-repart` on a developer workstation).
