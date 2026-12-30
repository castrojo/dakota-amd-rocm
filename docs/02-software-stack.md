---
title: Software Stack
section: Overview & Platform
description: "Components shipped in the amd-rocm sysext, host-vs-container boundary, filesystem layout, and systemd units."
order: 2
runme:
  version: v3
skipPrompts: true
---

# Software Stack

The `amd-rocm` sysext intentionally keeps the host layer lean and rock-solid: it ships the **ROCm 7.2.4 runtime**, **OpenCL ICD**, **Container Device Interface (CDI) generator**, and **GPU monitoring/control tools**, while heavy compilers and ML frameworks (`hipcc`, PyTorch, vLLM, SGLang, JAX, Unsloth, Primus, MIGraphX) run in pinned rootless Podman containers.

## `amd-rocm` Sysext Contents

| Component | Version | Primary Binaries / Libraries |
| --- | --- | --- |
| **HIP Runtime (`hip-runtime-amd`)** | `7.2.4` (`7.2.53211`) | `libamdhip64.so.7`, `libhiprtc.so.7`, `libhiprtc-builtins.so.7` |
| **HSA Runtime (`hsa-rocr`)** | `7.2.4` (`1.18.0`) | `libhsa-runtime64.so.1` |
| **Code Object Manager (`comgr`)** | `7.2.4` (`3.0.0`) | `libamd_comgr.so.3` |
| **ROCm Device Libraries** | `7.2.4` (`1.0.0`) | `/usr/lib/amdgcn/bitcode/` (`DEVICE_LIB_PATH`) |
| **ROCm OpenCL (`rocm-opencl`)** | `7.2.4` (`2.0.0`) | `libamdocl64.so.7`, `amdocl64.icd` |
| **ROCprofiler Register** | `7.2.4` (`0.6.0`) | `librocprofiler-register.so.0` |
| **GPU Discovery (`rocminfo`)** | `7.2.4` (`1.0.0`) | `rocminfo`, `rocm_agent_enumerator` |
| **AMD SMI (`amd-smi-lib`)** | `7.2.4` (`26.2.2`) | `amd-smi`, `libamd_smi.so.26` |
| **AMD Container Toolkit** | `1.4.0` | `amd-ctk`, `amd-container-runtime` |
| **LACT Headless (`lactd`)** | `v0.10.2` | `lact`, `lactd.service`, polkit action |
| **`amdgpu_top`** | `v0.11.5` | `amdgpu_top` |
| **System Utilities** | host-matched | `clinfo`, `lshw`, `amd-rocm-status`, `libdrm_amdgpu.so.1` (from Freedesktop SDK Mesa) |
| **CLI & Offline Docs** | `brew-preinstall` / `VERSION` | `amd-rocm.Brewfile` (`llmman`, `runme`), `/usr/share/doc/amd-rocm/index.html`, `/usr/share/doc/amd-rocm/runbooks/` |

> **Info**
>
> **Why keep PyTorch, vLLM, and compilers in containers?** Upstream ROCm ML stacks ship tens of gigabytes of architecture-specific `Tensile`/`hipBLASLt`/Triton kernels and pin specific Python/glibc builds. Running them in rootless Podman + CDI lets you switch between RDNA 3 (`gfx110X-all`), RDNA 4 (`gfx120X-all`), Strix Halo (`gfx1151`), and CDNA (`MI300`/`MI350`) images cleanly — and keeps `amd-rocm.raw` compact, fast to verify, and safe to update daily.

## Quick Tool Verification

```bash {"name":"stack-verify-tools","tag":"sysext-smoke,stack","interactive":"false"}
for cmd in rocminfo rocm_agent_enumerator amd-smi amd-ctk amd-container-runtime amdgpu_top lact clinfo lshw amd-rocm-status; do
  command -v "$cmd" >/dev/null || { echo "MISSING: $cmd" >&2; exit 1; }
done
amd-ctk version
amdgpu_top --version
```

## Filesystem Layout

The sysext lives strictly under `/usr` (zero `/etc`, zero `/usr/sbin`, zero `/usr/lib/os-release`, zero host GSettings schemas). The single mutable `/etc` default (`99-amd-rocm-limits.conf`) is seeded once via a `systemd-tmpfiles` `C` rule so local edits persist across upgrades.

| Path | Role |
| --- | --- |
| `/usr/bin/amd-rocm-status` | Concise sysext, driver, CDI, limits, and tooling health summary |
| `/usr/lib/amdgcn/bitcode` | ROCm device bitcode libraries (`DEVICE_LIB_PATH`) |
| `/usr/lib/environment.d/60-amd-rocm.conf` | Sets `DEVICE_LIB_PATH=/usr/lib/amdgcn/bitcode` |
| `/usr/lib/x86_64-linux-gnu/GL/default/OpenCL/vendors/amdocl64.icd` | OpenCL ICD registration for Freedesktop SDK ICD loader on Project Bluefin |
| `/usr/lib/udev/rules.d/71-amd-rocm-kfd.rules` | Sets `/dev/kfd` to `0666`, group `render`, `TAG+="uaccess"` (matches systemd `50-udev-default.rules`) |
| `/usr/lib/tmpfiles.d/amd-rocm.conf` | `C` rule seeding `/etc/security/limits.d/99-amd-rocm-limits.conf` (`memlock unlimited`, `nofile 1048576`) |
| `/usr/lib/systemd/system-preset/80-amd-rocm.preset` | Enables `amd-ctk-cdi.service` and `lactd.service` |
| `/usr/share/polkit-1/actions/io.github.ilya_zlobintsev.LACT.policy` | Polkit authorization for LACT profile hooks |
| `/usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container` | Rootless Podman Quadlet template for Prometheus GPU metrics |
| `/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile` | Preinstalls `llmman` and `runme` via Homebrew |
| `/usr/share/doc/amd-rocm/` | Offline HTML docs (`index.html`) and Runme notebooks (`runbooks/`) |
| `/usr/share/licenses/amd-rocm/` | Component license texts |

## Systemd Units

| Unit | Scope | Purpose |
| --- | --- | --- |
| `amd-ctk-cdi.service` | system | Oneshot (`ConditionPathExists=/dev/kfd`): runs `amd-ctk cdi generate --output=/run/cdi/amd.json` |
| `lactd.service` | system | Headless LACT GPU control daemon (`lact daemon`, `Nice=-10`); pair with Flathub LACT GUI |
| `systemd-sysext.service.d/50-amd-rocm.conf` | host drop-in | Installed by `just install` so PID 1 starts `lactd.service` and `amd-ctk-cdi.service` after sysext merge on every reboot |

All units include `10-amd-rocm.conf` drop-ins guarded by `ConditionKernelCommandLine=!systemd.sysext=0` and `ConditionPathExists=/usr/lib/extension-release.d/extension-release.amd-rocm`.

## Further Reading

- [ROCm 7.2 Documentation](https://rocm.docs.amd.com/)
- [AMD Container Toolkit](https://github.com/ROCm/container-toolkit)
- [LACT (Linux AMDGPU Control Tool)](https://github.com/ilya-zlobintsev/LACT)
