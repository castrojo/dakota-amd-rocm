---
title: "Performance Tuning: UMA, TTM & LACT"
section: Operations & Reference
description: "Tune Strix Halo UMA/TTM/GTT unified memory, PCIe Resizable BAR, LACT power limits and OverDrive, persistent MIOpen/Triton caches, and memlock/nofile limits on Project Bluefin."
order: 30
runme:
  version: v3
skipPrompts: true
---

# Performance Tuning: UMA, TTM & LACT

Practical Linux tuning for AMD Radeon workstations, **Strix Halo (`gfx1151`)** unified-memory systems, and sustained AI training or inference on Project Bluefin.

## Inspect Current Kernel Arguments, Memory Pools & Limits

```bash {"name":"tuning-inspect-host","tag":"sysext-smoke,tuning","interactive":"false"}
cat /proc/cmdline
echo "ulimit -l (memlock): $(ulimit -l)"
echo "ulimit -n (nofile):  $(ulimit -n)"
for f in /sys/module/ttm/parameters/pages_limit /sys/module/ttm/parameters/page_pool_size; do
  if [ -r "$f" ]; then
    echo "$f = $(cat "$f")"
  fi
done
```

## Strix Halo (`gfx1151`) & Ryzen AI Unified Memory (UMA / TTM / GTT)

On Ryzen AI Max / Strix Halo APUs (64–128 GB LPDDR5X), the Linux kernel's **TTM** (*Translation Table Maps*) subsystem caps dynamic GPU-allocatable system memory (GTT) — often around half of system RAM by default.

To unlock more unified memory for large LLMs (70B–120B+) or video generation pipelines, configure **one** of:
1. **BIOS / UEFI UMA carveout:** simplest option when firmware exposes a dedicated frame buffer size (e.g. 64 GB or 96 GB).
2. **Dynamic TTM kernel arguments** via `/usr/lib/bootc/kargs.d/` in your custom `bootc` image (keeps full RAM available to Linux when the GPU is idle!):

| Desired GTT Pool | `ttm.pages_limit` (4 KiB pages) | Kernel Arguments |
| --- | --- | --- |
| **~64 GiB** | `16777216` | `ttm.pages_limit=16777216 ttm.page_pool_size=16777216` |
| **~96 GiB** | `25165824` | `ttm.pages_limit=25165824 ttm.page_pool_size=25165824` |
| **~112 GiB** | `29360128` | `ttm.pages_limit=29360128 ttm.page_pool_size=29360128` |

> **Note**
>
> `amdgpu.gttsize` is deprecated on current mainline Linux kernels (`Configuring gttsize via module parameter is deprecated, please use ttm.pages_limit.`). Use `ttm.pages_limit` (and optionally `ttm.page_pool_size` for fast cached page reuse) instead.

> **Warning**
>
> Always leave at least **12–16 GiB** of unpinned RAM for the Linux kernel, Wayland compositor, and container runtimes. Over-allocating `ttm.pages_limit` on a 128 GB host causes out-of-memory kills or sluggish swapping under long LLM contexts.

## LACT Power Limits, Fan Curves & OverDrive

`dakota-amd-rocm` ships headless `lactd.service` (enabled by `just install`). Pair it with the Flathub LACT GUI (`io.github.ilya_zlobintsev.LACT`) to adjust power caps, thermal targets, and fan curves.

To unlock full OverDrive clock/voltage controls in `amdgpu`, custom `bootc` images can pass `amdgpu.ppfeaturemask=0xffffffff` via `/usr/lib/bootc/kargs.d/*.toml`.

## Verify PCIe Resizable BAR (ReBAR)

Discrete Radeon cards require **Above 4G Decoding** and **Resizable BAR / Smart Access Memory** enabled in UEFI for full BAR aperture bandwidth during large tensor transfers:

```bash {"name":"tuning-check-rebar","tag":"gpu-smoke,tuning","interactive":"false"}
for dev in /sys/bus/pci/devices/*; do
  if [ -r "$dev/vendor" ] && [ "$(cat "$dev/vendor")" = "0x1002" ] && [ -r "$dev/class" ]; then
    case "$(cat "$dev/class")" in
      0x03*)
        echo "=== AMD GPU $(basename "$dev") ==="
        head -n 6 "$dev/resource" || true
        ;;
    esac
  fi
done
```

## Persistent MIOpen, Triton & TunableOp Caches

Create reusable cache directories once and mount them into every PyTorch, vLLM, SGLang, and ComfyUI container:

```bash {"name":"tuning-create-caches","tag":"tuning","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/.cache/miopen/db" "$HOME/.cache/miopen/cache" "$HOME/.cache/triton" "$HOME/.cache/huggingface"
echo "Created ~/.cache/{miopen/db,miopen/cache,triton,huggingface}"
```

## Memory Limits & GNOME Power Modes

- **`/etc/security/limits.d/99-amd-rocm-limits.conf`** (seeded once via `tmpfiles.d` `C` rule) grants `@render`, `@video`, and `@wheel` `memlock unlimited` and `nofile 1048576`. Log out and back in once after `just install` so your session inherits them.
- **GNOME `power-profiles-daemon` coexistence:** Unlike `dakota-nvidia-dgx` (which replaces `power-profiles-daemon` with TuneD), `dakota-amd-rocm` leaves Project Bluefin's default `power-profiles-daemon` active so CPU/laptop power modes continue working seamlessly alongside `lactd.service`.

## Further Reading

- [LACT (Linux AMDGPU Control Tool)](https://github.com/ilya-zlobintsev/LACT)
- [AMD Kernel Driver Parameters (`amdgpu`)](https://docs.kernel.org/gpu/amdgpu/module-parameters.html)
- [Troubleshooting & Notices](08-troubleshooting-and-notices.md)
