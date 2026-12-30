# AMD ROCm standalone signed systemd-sysext for Project Bluefin Dakota.
# Repacks official SHA-256-pinned AMD ROCm 7.2.4 .debs + amd-container-toolkit
# + headless lactd (GUI stays a Flathub Flatpak) + amdgpu_top, plus tiny
# clinfo and lshw compiles. Folds host units, polkit policy, udev rules,
# environment.d, and tmpfiles.d C-rule limits template into /usr so stock
# Dakota works out of the box with zero /etc writes in the sysext image.
kind: manual

(?):
- arch != 'x86_64':
    (!): AMD ROCm sysext currently supports x86_64 only

variables:
  extension: amd-rocm
  extension-version: '2026.12.30.1'
  rocm_ver: '7.2.4'
  strip-binaries: ''

sources:
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/c/comgr7.2.4/comgr7.2.4_3.0.0.70204-93~24.04_amd64.deb
  ref: d710fc02e73f016245c50615def2713661bb5dc616dda65ada613487e2913d17
  filename: comgr.deb
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/h/hip-runtime-amd7.2.4/hip-runtime-amd7.2.4_7.2.53211.70204-93~24.04_amd64.deb
  ref: b6f4293233c35784f1b8b6e913c4a44b7a42fbcd1d6510cde9092d3f33d85082
  filename: hip-runtime-amd.deb
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/h/hsa-rocr7.2.4/hsa-rocr7.2.4_1.18.0.70204-93~24.04_amd64.deb
  ref: a40972c7403d743c8c625727e0c20cf459c90761c13981872e1c25a6fe1cd0cc
  filename: hsa-rocr.deb
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/r/rocm-device-libs7.2.4/rocm-device-libs7.2.4_1.0.0.70204-93~24.04_amd64.deb
  ref: 047064810f1e7f85f37fb800bad708e1e8bc4d0bba8a90b47c14299b9c15f9fd
  filename: rocm-device-libs.deb
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/r/rocm-opencl7.2.4/rocm-opencl7.2.4_2.0.0.70204-93~24.04_amd64.deb
  ref: 541fde6134a45c39bfaee7436d17407bd1480a197c7f57100308d0b47065a5b0
  filename: rocm-opencl.deb
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/r/rocminfo7.2.4/rocminfo7.2.4_1.0.0.70204-93~24.04_amd64.deb
  ref: 3420a460049b4dad7e793484f21bd4522a01fbdcd298727964a03feec0de4788
  filename: rocminfo.deb
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/r/rocprofiler-register7.2.4/rocprofiler-register7.2.4_0.6.0.70204-93~24.04_amd64.deb
  ref: db13f2ae7c6239aaaaaaf811b627e14b3694633d398905a47ace9fd4afa8cc93
  filename: rocprofiler-register.deb
- kind: remote
  url: radeon_repo:rocm/apt/7.2.4/pool/main/a/amd-smi-lib7.2.4/amd-smi-lib7.2.4_26.2.2.70204-93~24.04_amd64.deb
  ref: 7d569f375a1b92b348af1133f535752ff35c0c9ac289c76fbcbe35cdb65f55db
  filename: amd-smi-lib.deb
- kind: remote
  url: radeon_repo:amd-container-toolkit/apt/pool/main/a/amd-container-toolkit/amd-container-toolkit_1.3.0~26.04_amd64.deb
  ref: 05fb1232c94d138acc176402b2d3d9d2f2b28f243bff301ad454834fc24ec91e
  filename: amd-container-toolkit.deb
- kind: remote
  url: github_files:ilya-zlobintsev/LACT/releases/download/v0.10.2/lact-headless-0.10.2-0.amd64.ubuntu-2604.deb
  ref: 2ebd0211b0e081dc57b17d3e55fa464c4845517b92f7b3271c991c7656d3e172
  filename: lact-headless.deb
- kind: tar
  url: github_files:Umio-Yasuno/amdgpu_top/releases/download/v0.11.5/amdgpu_top-0.11.5-x86_64-unknown-linux-gnu.tar.gz
  ref: 5efd0b981d045096530d71536c02373d579f438e8bc7fa525fd7f031be326b54
  base-dir: ''
  directory: amdgpu-top
- kind: local
  path: files/amd-rocm
  directory: host-files
- kind: local
  path: scripts/menu-entry.sh

build-depends:
- core/sandbox-tools.bst
- freedesktop-sdk.bst:public-stacks/runtime-minimal.bst
- freedesktop-sdk.bst:components/binutils.bst
- freedesktop-sdk.bst:components/findutils.bst
- freedesktop-sdk.bst:components/grep.bst
- freedesktop-sdk.bst:components/tar.bst
- freedesktop-sdk.bst:components/xz.bst
- freedesktop-sdk.bst:components/zstd.bst
- freedesktop-sdk.bst:extensions/mesa/libdrm.bst
- amd-rocm/clinfo.bst
- amd-rocm/docs.bst
- amd-rocm/lshw.bst

config:
  build-commands:
  - |
    set -euo pipefail
    mkdir -p _unpack _deb
    extract_deb() {
      local deb="$1"
      local dst="$2"
      rm -rf "$dst" _deb/*
      mkdir -p "$dst"
      (cd _deb && ar x "../$deb")
      local data_tar
      data_tar="$(ls _deb/data.tar.* | head -n1)"
      case "$data_tar" in
        *.zst) zstd -dc "$data_tar" | tar --no-same-owner -xf - -C "$dst" ;;
        *.xz)  xz -dc "$data_tar" | tar --no-same-owner -xf - -C "$dst" ;;
        *.gz)  tar --no-same-owner -xzf "$data_tar" -C "$dst" ;;
        *)     tar --no-same-owner -xf "$data_tar" -C "$dst" ;;
      esac
    }
    for d in comgr hip-runtime-amd hsa-rocr rocm-device-libs rocm-opencl rocminfo rocprofiler-register amd-smi-lib amd-container-toolkit lact-headless; do
      extract_deb "${d}.deb" "_unpack/${d}"
    done

  install-commands:
  - |
    set -euo pipefail
    root='%{install-root}'
    usr="$root/usr"
    libdir="$root%{libdir}"
    units="$usr/lib/systemd/system"
    licenses="$usr/share/licenses/amd-rocm"
    rocm_dir="opt/rocm-%{rocm_ver}"

    mkdir -p "$usr/bin" "$libdir" "$libdir/GL/default/OpenCL/vendors" \
      "$usr/lib/amdgcn" "$usr/lib/environment.d" "$usr/lib/tmpfiles.d" \
      "$usr/lib/udev/rules.d" "$usr/lib/systemd/system-preset" \
      "$units" "$usr/share/amd-rocm" "$usr/share/polkit-1/actions" \
      "$usr/lib/extension-release.d" "$licenses"

    # Helper tools compiled from source
    install -Dm755 /usr/bin/clinfo "$usr/bin/clinfo"
    install -Dm755 /usr/bin/lshw "$usr/bin/lshw"
    install -Dm755 host-files/amd-rocm-status "$usr/bin/amd-rocm-status"

    # Rootless Podman Quadlet template for AMD Device Metrics Exporter
    install -Dm644 host-files/amd-device-metrics-exporter.container \
      "$usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container"

    # AMD ROCm Homebrew preinstall drop-in (llmman + runme)
    install -Dm644 host-files/amd-rocm.Brewfile \
      "$usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile"
    install -Dm755 menu-entry.sh "$usr/libexec/amd-rocm-menu"
    install -Dm755 host-files/50-amd-rocm-menu.sh "$usr/share/ublue-os/user-setup.hooks.d/50-amd-rocm-menu.sh"
    install -Dm644 host-files/amd-rocm-menu.service "$usr/lib/systemd/user/amd-rocm-menu.service"
    mkdir -p "$usr/lib/systemd/user/graphical-session.target.wants"
    ln -sf ../amd-rocm-menu.service "$usr/lib/systemd/user/graphical-session.target.wants/amd-rocm-menu.service"

    # Offline self-contained HTML documentation and Runme runbooks
    mkdir -p "$usr/share/doc"
    cp -a /usr/share/doc/amd-rocm "$usr/share/doc/"

    # amdgpu_top prebuilt tarball
    amdgpu_top_bin="$(find amdgpu-top -type f -name amdgpu_top | head -n1)"
    test -n "$amdgpu_top_bin"
    install -Dm755 "$amdgpu_top_bin" "$usr/bin/amdgpu_top"

    # lact-headless daemon/CLI (GUI stays a Flathub Flatpak)
    lact_bin="$(find _unpack/lact-headless -type f -name lact | head -n1)"
    test -n "$lact_bin"
    install -Dm755 "$lact_bin" "$usr/bin/lact"

    # amd-container-toolkit (amd-ctk + amd-container-runtime)
    for b in amd-ctk amd-container-runtime; do
      src="$(find _unpack/amd-container-toolkit -type f -name "$b" | head -n1)"
      test -n "$src"
      install -Dm755 "$src" "$usr/bin/$b"
    done

    # ROCm binaries (rocminfo, rocm_agent_enumerator)
    for b in rocminfo rocm_agent_enumerator; do
      src="$(find _unpack/rocminfo -type f -o -type l | grep "/bin/${b}$" | head -n1)"
      test -n "$src"
      cp -a "$src" "$usr/bin/$b"
    done

    # ROCm shared libraries
    for pkg_pat in \
      "comgr:libamd_comgr.so" \
      "hip-runtime-amd:libamdhip64.so" \
      "hip-runtime-amd:libhiprtc.so" \
      "hip-runtime-amd:libhiprtc-builtins.so" \
      "hsa-rocr:libhsa-runtime64.so" \
      "rocm-opencl:libamdocl64.so" \
      "rocprofiler-register:librocprofiler-register.so" \
      "amd-smi-lib:libamd_smi.so"
    do
      pkg="${pkg_pat%%:*}"
      pat="${pkg_pat#*:}"
      found=0
      while IFS= read -r -d '' f; do
        cp -a "$f" "$libdir/"
        found=1
      done < <(find "_unpack/${pkg}" \( -type f -o -type l \) -name "${pat}*" -print0)
      if [ "$found" -ne 1 ]; then
        echo "ERROR: Could not find ${pat}* in _unpack/${pkg}" >&2
        exit 1
      fi
    done

    # Dakota-matching libdrm_amdgpu (lives under GL/default/lib on FSDK mesa extension)
    found_drm=0
    for drm_dir in /usr/lib/x86_64-linux-gnu/GL/default/lib /usr/lib/x86_64-linux-gnu; do
      if compgen -G "${drm_dir}/libdrm_amdgpu.so*" >/dev/null; then
        cp -a "${drm_dir}/libdrm_amdgpu.so"* "$libdir/"
        found_drm=1
        break
      fi
    done
    if [ "$found_drm" -ne 1 ]; then
      echo "ERROR: Could not find libdrm_amdgpu.so* in sandbox" >&2
      exit 1
    fi

    # ROCm device bitcode libraries
    bitcode_dir="$(find _unpack/rocm-device-libs -type d -path '*/amdgcn/bitcode' | head -n1)"
    test -n "$bitcode_dir"
    cp -a "$bitcode_dir" "$usr/lib/amdgcn/bitcode"

    # amd-smi Python CLI & runtime files
    if [ -d "_unpack/amd-smi-lib/${rocm_dir}/share/amd_smi" ]; then
      cp -a "_unpack/amd-smi-lib/${rocm_dir}/share/amd_smi" "$usr/share/amd_smi"
    fi
    if [ -d "_unpack/amd-smi-lib/${rocm_dir}/libexec/amdsmi_cli" ]; then
      mkdir -p "$usr/libexec"
      cp -a "_unpack/amd-smi-lib/${rocm_dir}/libexec/amdsmi_cli" "$usr/libexec/amdsmi_cli"
    fi
    amd_smi_py="$(find _unpack/amd-smi-lib -type f -name 'amdsmi_cli.py' | head -n1 || true)"
    if [ -n "$amd_smi_py" ]; then
      cat > "$usr/bin/amd-smi" <<'WRAP'
    #!/bin/sh
    export PYTHONPATH="/usr/share/amd_smi:/usr/libexec/amdsmi_cli${PYTHONPATH:+:$PYTHONPATH}"
    exec /usr/bin/python3 /usr/libexec/amdsmi_cli/amdsmi_cli.py "$@"
    WRAP
      chmod 0755 "$usr/bin/amd-smi"
    else
      src="$(find _unpack/amd-smi-lib \( -type f -o -type l \) -path '*/bin/amd-smi' | head -n1)"
      test -n "$src"
      cp -a "$src" "$usr/bin/amd-smi"
    fi

    # OpenCL ICD registration for Freedesktop SDK ICD loader on Dakota
    install -Dm644 host-files/amdocl64.icd "$libdir/GL/default/OpenCL/vendors/amdocl64.icd"

    # Standalone host integration (folded into /usr, zero /etc writes)
    install -Dm644 host-files/amd-ctk-cdi.service "$units/amd-ctk-cdi.service"
    install -Dm644 host-files/lactd.service "$units/lactd.service"
    for unit in amd-ctk-cdi.service lactd.service; do
      install -Dm644 host-files/10-amd-rocm.conf "$units/$unit.d/10-amd-rocm.conf"
    done
    install -Dm644 host-files/80-amd-rocm.preset "$usr/lib/systemd/system-preset/80-amd-rocm.preset"
    install -Dm644 host-files/io.github.ilya_zlobintsev.LACT.policy \
      "$usr/share/polkit-1/actions/io.github.ilya_zlobintsev.LACT.policy"
    install -Dm644 host-files/71-amd-rocm-kfd.rules "$usr/lib/udev/rules.d/71-amd-rocm-kfd.rules"
    install -Dm644 host-files/60-amd-rocm.conf "$usr/lib/environment.d/60-amd-rocm.conf"
    install -Dm644 host-files/amd-rocm.tmpfiles.conf "$usr/lib/tmpfiles.d/amd-rocm.conf"
    install -Dm644 host-files/99-amd-rocm-limits.conf "$usr/share/amd-rocm/99-amd-rocm-limits.conf"

    # Licenses
    for lic in clinfo lshw; do
      if [ -d "/usr/share/licenses/$lic" ]; then
        cp -a "/usr/share/licenses/$lic" "$licenses/"
      fi
    done

    # Systemd 262 DDI extension-release (omit IMAGE_ID/IMAGE_VERSION so it matches any Dakota host)
    case "%{arch}" in
      x86_64)  ext_arch="x86-64" ;;
      aarch64) ext_arch="arm64" ;;
      *)       echo "Unsupported arch: %{arch}" >&2; exit 1 ;;
    esac
    cat > "$usr/lib/extension-release.d/extension-release.%{extension}" <<EOF
    ID=_any
    ARCHITECTURE=${ext_arch}
    SYSEXT_SCOPE=system
    SYSEXT_ID=%{extension}
    SYSEXT_VERSION_ID=%{extension-version}
    EXTENSION_RELOAD_MANAGER=1
    EOF

    # Safety invariants: never shadow /usr/sbin, /usr/lib/os-release, /etc, or host gschemas
    for forbidden in \
      "$root/etc" \
      "$usr/sbin" \
      "$usr/lib/os-release" \
      "$usr/share/glib-2.0/schemas"
    do
      if [ -e "$forbidden" ]; then
        echo "ERROR: Forbidden path in sysext tree: $forbidden" >&2
        exit 1
      fi
    done

    chmod -R u=rwX,go=rX "$usr"
