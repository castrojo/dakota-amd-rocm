set shell := ["bash", "-euo", "pipefail", "-c"]

version := `tr -d '[:space:]' < VERSION`

default:
    @just --list

# Install and enable the signed AMD ROCm sysext on Dakota
install:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo install -d /etc/verity.d /etc/sysupdate.amd-rocm.d /etc/systemd

    # Install dm-verity certificate
    sudo install -m 0644 keys/amd-rocm-sysext-verity.crt /etc/verity.d/amd-rocm-sysext-verity.crt

    # Append OpenPGP metadata key idempotently without clobbering existing sysext keys
    if [ -f /etc/systemd/import-pubring.gpg ] && [ ! -f /etc/systemd/import-pubring.pgp ]; then
      KEYRING=/etc/systemd/import-pubring.gpg
    else
      KEYRING=/etc/systemd/import-pubring.pgp
    fi
    FPR="$(gpg --show-keys --with-colons keys/amd-rocm-sysext-gpg.pgp | awk -F: '/^fpr:/{print $10; exit}')"
    if [ -s "$KEYRING" ] && gpg --show-keys --with-colons "$KEYRING" 2>/dev/null | grep -qxF "fpr:::::::::${FPR}:"; then
      echo "OpenPGP key ${FPR} already present in ${KEYRING}."
    else
      sudo tee -a "$KEYRING" < keys/amd-rocm-sysext-gpg.pgp >/dev/null
      echo "Added OpenPGP key ${FPR} to ${KEYRING}."
    fi

    # Install systemd-sysupdate component and transfer definitions
    sudo install -m 0644 sysupdate.amd-rocm.component /etc/sysupdate.amd-rocm.component
    sudo install -m 0644 sysupdate.amd-rocm.d/50-amd-rocm.transfer /etc/sysupdate.amd-rocm.d/50-amd-rocm.transfer

    # Download, verify, enable systemd-sysext, and merge
    sudo /usr/lib/systemd/systemd-sysupdate --component=amd-rocm update
    sudo systemctl enable --now systemd-sysext.service
    sudo systemd-sysext --image-policy=root=signed refresh

    # Apply safe post-merge host refreshes
    sudo systemd-sysusers
    sudo systemd-tmpfiles --create /usr/lib/tmpfiles.d/amd-rocm.conf
    sudo udevadm control --reload-rules
    sudo udevadm trigger
    sudo ldconfig

    # Turn on LACT daemon and AMD CDI generator out of the box
    sudo systemctl enable --now lactd.service
    sudo systemctl enable amd-ctk-cdi.service
    sudo systemctl start amd-ctk-cdi.service || true

    # Ensure PID 1 starts enabled AMD ROCm units after systemd-sysext merges on every reboot
    sudo install -d /etc/systemd/system/systemd-sysext.service.d
    sudo tee /etc/systemd/system/systemd-sysext.service.d/50-amd-rocm.conf >/dev/null <<'EOF'
    [Service]
    ExecStartPost=-/usr/bin/systemctl --no-block start lactd.service amd-ctk-cdi.service
    EOF
    sudo systemctl daemon-reload

    echo ""
    echo "AMD ROCm sysext installed and active (ROCm 7.2.4, amd-ctk CDI, lactd, amd-smi, amdgpu_top, clinfo)."
    echo "Tip: install the LACT GUI from Flathub if you want a graphical control app:"
    echo "  flatpak install flathub io.github.ilya_zlobintsev.LACT"
    echo "Optional: enable automatic signed updates with:"
    echo "  sudo systemctl enable --now systemd-sysupdate-update.timer"

# Remove the AMD ROCm sysext from Dakota
uninstall:
    #!/usr/bin/env bash
    set -euo pipefail
    sudo rm -f /etc/systemd/system/systemd-sysext.service.d/50-amd-rocm.conf
    sudo rmdir /etc/systemd/system/systemd-sysext.service.d 2>/dev/null || true
    sudo systemctl disable --now lactd.service amd-ctk-cdi.service 2>/dev/null || true
    sudo systemd-sysext unmerge
    sudo rm -rf \
      /var/lib/extensions/amd-rocm.raw.v \
      /etc/sysupdate.amd-rocm.component \
      /etc/sysupdate.amd-rocm.d \
      /etc/verity.d/amd-rocm-sysext-verity.crt
    sudo systemd-sysext refresh
    sudo systemctl daemon-reload
    sudo udevadm control --reload-rules
    sudo ldconfig
    echo "AMD ROCm sysext removed (user data and /etc edits preserved)."

# Static shell & Python validation (safe on localhost)
lint:
    bash -n scripts/*.sh
    if command -v shellcheck >/dev/null 2>&1; then shellcheck scripts/*.sh; fi
    python3 -m py_compile scripts/update-sources.py
    python3 scripts/update-sources.py --check-pins

# Submit build, Dakota ABI verification, signing & publish workflow to exo
exo-build ref="main" publish="true":
    argo submit -n argo exo/build-workflow.yaml -p ref="{{ref}}" -p publish-github-release="{{publish}}" --watch

# Pack staged rootfs into a signed or unsigned EROFS + dm-verity sysext DDI
package key="" cert="":
    VERITY_SIGNING_KEY="{{key}}" VERITY_SIGNING_CERT="{{cert}}" ./scripts/pack-sysext.sh

# Verify a built .raw sysext image
verify raw cert="":
    ./scripts/verify-sysext.sh "{{raw}}" "{{cert}}"
