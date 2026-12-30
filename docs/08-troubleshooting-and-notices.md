---
title: Troubleshooting & Notices
section: Operations & Reference
description: "Fixes for /dev/kfd permissions, CDI, HSA_OVERRIDE_GFX_VERSION, MES hangs, Strix Halo UMA caps, MIOpen cold starts, ComfyUI CUDA wheels, memlock, and dm-verity."
order: 33
runme:
  version: v3
skipPrompts: true
---

# Troubleshooting & Notices

Real-world diagnostics for the most common AMD ROCm issues reported across Linux workstations, forums, and community threads.

### 1. `/dev/kfd` or `/dev/dri` Permission Denied in Rootless Podman

Always pass `--group-add keep-groups` alongside `--device amd.com/gpu=all`. For headless SSH sessions (where `systemd-logind` does not grant `uaccess` ACLs), ensure your user belongs to `render` and `video`:

```bash {"name":"troubleshoot-kfd-perms","tag":"gpu-smoke,troubleshoot","interactive":"false"}
ls -l /dev/kfd /dev/dri/renderD*
id
```

### 2. `amd-ctk cdi list` Is Empty or `/run/cdi/amd.json` Is Missing

```bash {"name":"troubleshoot-cdi-refresh","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
systemctl status amd-ctk-cdi.service --no-pager || true
sudo systemctl start amd-ctk-cdi.service
amd-ctk cdi list
```

### 3. `hipErrorNoBinaryForGpu` or "Invalid Device Function"

First check your native `gfx` target with `rocm_agent_enumerator` and ensure your container tag matches (for example `rocm/vllm:*gfx110X-all*`, `gfx120X-all`, or `gfx1151`). **Do not** set cross-generation `HSA_OVERRIDE_GFX_VERSION` overrides — see [Bare-Metal ROCm & GPUs](04-bare-metal-rocm-and-gpus.md).

### 4. MES Hangs, `REMOVE_QUEUE` Timeouts & GPU Resets

Long-running inference or multi-process context switching can occasionally log `amdgpu: MES failed to respond to msg=REMOVE_QUEUE` followed by a GPU reset. Inspect recent kernel driver events:

```bash {"name":"troubleshoot-mes-logs","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
journalctl -k -g 'amdgpu|MES|ring|reset' -n 50 --no-pager || true
```

Mitigations: update to the latest Project Bluefin kernel (`sudo bootc upgrade`), remove any stale `HSA_OVERRIDE_GFX_VERSION`, keep `--gpu-memory-utilization` at `0.75–0.80` on desktop GPUs, and cap runaway transient power spikes in LACT.

### 5. Strix Halo Shows Only ~15.5 GB VRAM on a 64–128 GB System

Tools inspecting only the static BIOS UMA carveout ignore the dynamic Linux **GTT** pool. Verify `amdgpu_top` or configure `ttm.pages_limit` (`amdgpu.gttsize` is deprecated on current mainline kernels) — see [Performance Tuning: UMA, TTM & LACT](05-tuning-uma-and-lact.md).

### 6. 40-Minute Cold Starts from MIOpen / AOTriton Autotuning

Mount **both** persistent MIOpen directories (`~/.cache/miopen/db:/root/.config/miopen` for `MIOPEN_USER_DB_PATH` and `~/.cache/miopen/cache:/root/.cache/miopen` for `MIOPEN_CUSTOM_CACHE_DIR`) plus `~/.cache/triton` into every ML container so both tuning DBs and compiled kernel binaries survive container restarts.

### 7. ComfyUI Stops Seeing Your AMD GPU After Installing a Custom Node

A custom node's `requirements.txt` likely replaced ROCm PyTorch with a CUDA wheel. Check `python3 -c "import torch; print(torch.__version__, torch.version.hip)"` inside `/workspace/.venv` — if `torch.version.hip` is `None`, recreate the venv with `--system-site-packages` and strip `torch`/`torchvision`/`torchaudio` lines before installing node requirements (see [Generative Media & Multimodal](workloads/05-generative-media-multimodal.md)).

### 8. `ulimit -l` (memlock) Is Not `unlimited`

Check `/etc/security/limits.d/99-amd-rocm-limits.conf`, ensure your user is in `render`, `video`, or `wheel`, then **log out and back in once**.

### 9. `llmman` / `runme` Missing After Install

```bash {"name":"troubleshoot-brew-preinstall","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
systemctl --user start brew-preinstall.service
journalctl --user -u brew-preinstall.service -n 40 --no-pager
```

### 10. `bootc usr-overlay` Conflict & Expected `dm-verity` `-ENOKEY` Log

- Do **not** combine `systemd-sysext` with `bootc usr-overlay` at the same time (Linux overlayfs stacking limit, `bootc-filesystem(7)`).
- Seeing `verity: Root hash verification failed (-ENOKEY)` in `journalctl -k` when mounting a third-party signed sysext is normal — `systemd-sysext` verifies the signature against `/etc/verity.d/amd-rocm-sysext-verity.crt` immediately after.

Verify installed signing keys:

```bash {"name":"troubleshoot-verity-keys","tag":"troubleshoot","excludeFromRunAll":"true","interactive":"false"}
openssl x509 -in /etc/verity.d/amd-rocm-sysext-verity.crt -noout -subject -dates
gpg --show-keys /etc/systemd/import-pubring.pgp 2>/dev/null || gpg --show-keys /etc/systemd/import-pubring.gpg
```

## Licenses & Notices

Component licenses live at `/usr/share/licenses/amd-rocm/`.

- **AMD:** Independent Project Bluefin documentation; not affiliated with or endorsed by Advanced Micro Devices, Inc. See the [official AMD ROCm documentation](https://rocm.docs.amd.com/) for upstream reference material.
- **CNCF:** Container Device Interface (CDI), Prometheus, and OpenTelemetry are hosted by the [Cloud Native Computing Foundation](https://www.cncf.io/).
