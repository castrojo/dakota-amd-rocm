---
title: Overview
section: Overview & Platform
description: "AMD ROCm 7.2.4 userspace compute runtime and workstation tooling as a signed systemd-sysext for Project Bluefin."
order: 1
runme:
  version: v3
skipPrompts: true
---

# AMD ROCm 7.2.4 on Project Bluefin

**`dakota-amd-rocm`** ships a signed, read-only `systemd-sysext` DDI (EROFS + `dm-verity`) delivering the **AMD ROCm 7.2.4** compute runtime, container toolkit, and GPU workstation tooling to stock **Project Bluefin** (`x86-64`) — with zero host `/etc` writes inside the image and zero out-of-tree DKMS kernel modules required.

## Architecture

| Layer | Delivered By | Contents |
| --- | --- | --- |
| **Host OS** | Project Bluefin (`bootc`) | Mainline Linux `amdgpu` + KFD (`/dev/kfd`) kernel driver, Mesa RADV/Vulkan userspace, Wayland KMS, rootless Podman, `systemd-boot` |
| **ROCm Sysext** | `amd-rocm.raw` (`component:amd-rocm`) | ROCm 7.2.4 core runtime (`libamd_comgr`, `libamdhip64`, `libhiprtc`, `libhsa-runtime64`, `libamdocl64`, `librocprofiler-register`, `rocm-device-libs`), `rocminfo`, `rocm_agent_enumerator`, `amd-smi`, `amd-ctk` + `amd-container-runtime`, headless `lactd`, `amdgpu_top`, `clinfo`, `lshw`, `amd-rocm-status`, `llmman` + `runme` Brewfile, offline docs & runbooks |
| **Userspace** | Podman + CDI, Flatpak, Homebrew | `rocm/pytorch`, `rocm/vllm`, `lmsysorg/sglang`, `rocm/atom`, `rocm/jax`, `unsloth-rocm`, `llama.cpp`, ComfyUI Quadlets, LACT GUI & Blender Flatpaks |

## Supported GPU Architecture Matrix (ROCm 7.2.4)

| Family | Architecture Target | Representative Hardware | Primary Linux Use Cases |
| --- | --- | --- | --- |
| **CDNA 4** | `gfx950` | Instinct MI350X, MI355X | Frontier LLM training & serving (MXFP4/FP8), Primus, SGLang, ATOM |
| **CDNA 3** | `gfx942` | Instinct MI300X, MI300A, MI325X | High-bandwidth LLM serving, vLLM, SGLang, ROCm-DS, HPC |
| **CDNA 2** | `gfx90a` | Instinct MI250X, MI250, MI210 | Scientific HPC, PyTorch, JAX, OpenMP offload |
| **RDNA 4** | `gfx1200` / `gfx1201` | Radeon RX 9060 XT, RX 9070, RX 9070 XT, Radeon AI PRO R9700 | Local LLMs, vLLM (`gfx120X-all`), ComfyUI, HIP/Triton, Blender |
| **RDNA 3** | `gfx1100` / `gfx1101` / `gfx1102` | Radeon RX 7900 XTX / XT / GRE, RX 7800 XT / 7700 XT, Radeon PRO W7900 / W7800 / W7700 | Workstations, vLLM (`gfx110X-all`), Unsloth, ComfyUI, OpenCL/HIP |
| **RDNA 3.5 (APU)** | `gfx1150` / `gfx1151` | Ryzen AI 300 (Strix Point), Ryzen AI Max+ 395 / Radeon 8060S (Strix Halo UMA) | Large-context local LLMs & VLMs in 64–128 GB unified memory, vLLM (`gfx1151`), `llama.cpp` |

> **Note**
>
> **Mainline `amdgpu` vs. out-of-tree installers:** Project Bluefin ships a current mainline Linux kernel with in-tree `amdgpu` and KFD support. Do **not** install out-of-tree DKMS driver bundles on Project Bluefin — the `amd-rocm` sysext pairs directly with the host kernel driver and keeps heavy ML stacks isolated in rootless Podman containers.

## Verify Your Workstation

```bash {"name":"overview-status","tag":"sysext-smoke,overview","interactive":"false"}
amd-rocm-status
```

```bash {"name":"overview-rocm-podman","tag":"gpu-smoke,overview","interactive":"false"}
podman run --rm --device amd.com/gpu=all --group-add keep-groups \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full amd-smi list
```

```bash {"name":"overview-verify-images","tag":"ci,overview","interactive":"false"}
skopeo inspect --raw docker://docker.io/rocm/dev-ubuntu-26.04:7.14.1-full >/dev/null
echo "Verified docker.io/rocm/dev-ubuntu-26.04:7.14.1-full"
```

## Where to Go Next

- [Software Stack](02-software-stack.md) — exact pinned components, host-vs-container boundary, and systemd units.
- [Containers & Podman](03-containers-podman.md) — rootless Podman + CDI (`amd.com/gpu=all`), `--group-add keep-groups`, and cache mounts.
- [Workload Catalog](workloads/00-workload-catalog.md) — all 10 Runme-testable AMD ROCm workload pillars covering LLM serving, fine-tuning, MIGraphX/Quark, ComfyUI, ROCm-DS, HIP/rocprof, ROCm-LS, observability, and agents/RAG.
- [Performance Tuning: UMA, TTM & LACT](05-tuning-uma-and-lact.md) — Strix Halo unified memory, ReBAR, LACT power limits, and cache persistence.
