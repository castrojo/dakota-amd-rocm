---
title: Installation & Removal
section: Operations & Reference
description: "Install, manually deploy without cloning, coexist with NVIDIA/Intel sysexts, or cleanly remove dakota-amd-rocm on Project Bluefin."
order: 32
runme:
  version: v3
skipPrompts: true
---

# Installation & Removal

Requires a stock **Project Bluefin** `x86-64` system with an AMD GPU (`amdgpu` kernel driver).

```bash {"name":"install-check-driver","tag":"gpu-smoke,install","interactive":"false"}
test -e /dev/kfd && ls -l /dev/kfd /dev/dri/renderD*
```

## Quick Install

```bash {"name":"install-quick","tag":"install","excludeFromRunAll":"true","interactive":"false"}
git clone https://github.com/castrojo/dakota-amd-rocm.git
cd dakota-amd-rocm
just install
```

What `just install` configures:
1. Installs `amd-rocm-sysext-verity.crt` into `/etc/verity.d/` and idempotently appends the OpenPGP key to `/etc/systemd/import-pubring.pgp` (preserving any existing NVIDIA/Intel sysext keys).
2. Installs `sysupdate.amd-rocm.component` and `50-amd-rocm.transfer`, downloads and verifies the signed DDI, enables `systemd-sysext.service` and `systemd-sysupdate-update.timer`, and merges with `--image-policy=root=signed`.
3. Runs `systemd-sysusers`, `systemd-tmpfiles --create /usr/lib/tmpfiles.d/amd-rocm.conf`, `udevadm`, and `ldconfig`.
4. Enables and starts `lactd.service` and `amd-ctk-cdi.service`, and adds `/etc/systemd/system/systemd-sysext.service.d/50-amd-rocm.conf` so both start automatically after sysext merge on every reboot.
5. Runs `scripts/session-integrate.sh install`: sets `DEVICE_LIB_PATH` and Homebrew `PATH` live, triggers `brew-preinstall` for `llmman` and `runme`, and adds **AMD ROCm Documentation** (slot `22`) right under **Documentation** in the GNOME command menu.
6. Runs `amd-rocm-status`.

Log out and back in once so `memlock unlimited` (GPU DMA memory pinning) takes effect.

## Optional LACT GUI Flatpak

```bash {"name":"install-lact-gui","tag":"install","excludeFromRunAll":"true","interactive":"false"}
flatpak install -y flathub io.github.ilya_zlobintsev.LACT
```

## Manual Install (Without Cloning)

```bash {"name":"install-manual","tag":"install","excludeFromRunAll":"true","interactive":"false"}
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

## Coexistence with NVIDIA & Intel Sysexts

All three GPU sysexts coexist cleanly on the same Project Bluefin workstation:
- Separate sysext IDs, `/var/lib/extensions/<name>.raw.v/`, `updatectl` components, Brewfiles, Quadlets, and `/usr/share/doc/<name>/` trees.
- Separate GNOME Custom Command Menu slots right under **Documentation**: **NVidia Documentation** (`20`), **Intel oneAPI Documentation** (`21`), and **AMD ROCm Documentation** (`22`).
- OpenPGP keys are appended idempotently to `/etc/systemd/import-pubring.pgp` without clobbering existing keys.

## Uninstall

```bash {"name":"install-uninstall","tag":"install","excludeFromRunAll":"true","interactive":"false"}
cd dakota-amd-rocm
just uninstall
```

User data and custom `/etc` edits are preserved.
