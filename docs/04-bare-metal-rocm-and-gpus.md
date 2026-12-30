---
title: Bare-Metal ROCm & GPUs
section: Overview & Platform
description: "Inspect AMD GPUs with rocminfo, amd-smi, and clinfo; GPU visibility variables; HSA_OVERRIDE_GFX_VERSION guidance; OpenCL ICD; and Strix Halo UMA basics."
order: 4
runme:
  version: v3
skipPrompts: true
---

# Bare-Metal ROCm & GPUs

The `amd-rocm` sysext exposes discovery, telemetry, OpenCL, and HIP runtime libraries directly on the host so desktop apps (like Blender and darktable) and host diagnostics work out of the box.

## Inspect Your AMD Hardware

```bash {"name":"rocm-inspect-host","tag":"gpu-smoke,bare-metal","interactive":"false"}
rocm_agent_enumerator
rocminfo | grep -E 'Name:|Marketing Name:|Agent Type:' | head -n 24
amd-smi list
```

Check OpenCL ICD registration and PCI topology:

```bash {"name":"rocm-check-opencl","tag":"sysext-smoke,bare-metal","interactive":"false"}
clinfo --list || true
lshw -short -C display 2>/dev/null || true
```

## Key ROCm Environment Variables

| Variable | Purpose | Recommended Setting |
| --- | --- | --- |
| `DEVICE_LIB_PATH` | Path to AMD GPU LLVM bitcode libraries (`comgr` / runtime compilation) | `/usr/lib/amdgcn/bitcode` (set automatically by `60-amd-rocm.conf`) |
| `ROCR_VISIBLE_DEVICES` | Filters GPUs at the HSA/ROCr runtime layer (applies to HIP, OpenCL, PyTorch, vLLM) | Unset for all GPUs, or `0`, `1`, `GPU-<UUID>` |
| `HIP_VISIBLE_DEVICES` | Filters GPUs only at the HIP API layer (index relative to `ROCR_VISIBLE_DEVICES`) | Prefer `ROCR_VISIBLE_DEVICES` for consistent behavior |
| `MIOPEN_USER_DB_PATH` | Persistent directory for MIOpen tuning database (`.ukdb`/`.kdb`) | `$HOME/.cache/miopen/db` (mounted to `/root/.config/miopen`) |
| `MIOPEN_CUSTOM_CACHE_DIR` | Persistent directory for compiled MIOpen kernel binaries (prevents JIT recompiles) | `$HOME/.cache/miopen/cache` (mounted to `/root/.cache/miopen`) |
| `PYTORCH_TUNABLEOP_ENABLED` | Enables runtime GEMM tuning in PyTorch (`hipBLASLt` / `rocBLAS`) | `1` when benchmarking steady-state workloads |
| `TORCH_ROCM_AOTRITON_ENABLE_EXPERIMENTAL` | Enables Flash/memory-efficient SDPA attention via AOTriton on RDNA 3/3.5/4 | `1` for ComfyUI, diffusion, and PyTorch attention |

## `HSA_OVERRIDE_GFX_VERSION`: Truth & Safety Guide

`HSA_OVERRIDE_GFX_VERSION` is one of the most misunderstood variables in AMD Linux forums. Treat it as a **last-resort workaround for older unlisted silicon**, never as a default flag.

| GPU Family | Native `gfx` ID | Set `HSA_OVERRIDE_GFX_VERSION`? | Notes |
| --- | --- | --- | --- |
| **CDNA 2 / 3 / 4** (Instinct MI200/300/350) | `gfx90a`, `gfx942`, `gfx950` | **No — leave unset** | First-class native support in ROCm 7.2.4 |
| **RDNA 4** (RX 9060/9070, R9700) | `gfx1200`, `gfx1201` | **No — leave unset** | Native support; use `rocm/vllm:*gfx120X-all*` images |
| **RDNA 3** (RX 7600–7900 XTX, W7700–W7900) | `gfx1100`, `gfx1101`, `gfx1102` | **No — leave unset** | Native support; cross-gen overrides cause hangs or garbage output |
| **RDNA 3.5** (Strix Point / Strix Halo) | `gfx1150`, `gfx1151` | **No — leave unset** | Native support in ROCm 7.2.4 & `rocm/vllm:*gfx1151*` |
| **RDNA 2** (RX 6600 / 6700 XT) | `gfx1032`, `gfx1031` | Sometimes `10.3.0` | Only if a container lacks `gfx1031`/`gfx1032` kernels (`hipErrorNoBinaryForGpu`) |

> **Caution**
>
> **Never apply cross-generation overrides** (for example overriding RDNA 4 `gfx1201` or Strix Halo `gfx1151` to `11.0.0`). Even when a container starts without throwing `hipErrorNoBinaryForGpu`, mismatched wave/instruction encodings trigger silent hangs, MES queue eviction resets, or corrupted tensor outputs.

Verify no stale override is polluting your shell:

```bash {"name":"rocm-check-env-vars","tag":"sysext-smoke,bare-metal","interactive":"false"}
echo "DEVICE_LIB_PATH=${DEVICE_LIB_PATH:-unset}"
echo "HSA_OVERRIDE_GFX_VERSION=${HSA_OVERRIDE_GFX_VERSION:-unset}"
echo "ROCR_VISIBLE_DEVICES=${ROCR_VISIBLE_DEVICES:-unset}"
```

## OpenCL ICD on Project Bluefin (Freedesktop SDK)

Project Bluefin's Freedesktop SDK OpenCL ICD loader discovers vendors under `/usr/lib/x86_64-linux-gnu/GL/default/OpenCL/vendors/`. The sysext installs `amdocl64.icd` pointing to `libamdocl64.so`, enabling GPU OpenCL acceleration for creative applications such as **darktable** and **DaVinci Resolve** without extra host edits.

## Strix Halo (`gfx1151`) Unified Memory Primer

On Ryzen AI Max / Strix Halo systems (64–128 GB LPDDR5X unified memory), `amdgpu` exposes memory in two pools:
1. **Dedicated VRAM carveout** (set in BIOS/UEFI, often 512 MB–16 GB by default).
2. **Dynamic GTT (Graphics Translation Table) pool** (shared system RAM managed by Linux kernel TTM).

Because older tools inspect only the static VRAM carveout, users often see "~15.5 GB VRAM" reported on a 128 GB laptop or mini-PC. See [Performance Tuning: UMA, TTM & LACT](05-tuning-uma-and-lact.md) for configuring `ttm.pages_limit` cleanly through `bootc` kernel arguments.

## Further Reading

- [ROCm GPU Compatibility & System Requirements](https://rocm.docs.amd.com/projects/install-on-linux/en/latest/reference/system-requirements.html)
- [AMD SMI Documentation](https://rocm.docs.amd.com/projects/amdsmi/en/latest/)
- [Performance Tuning: UMA, TTM & LACT](05-tuning-uma-and-lact.md)
