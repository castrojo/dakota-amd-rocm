---
title: "LLM Serving (vLLM, SGLang & ATOM)"
section: Hero Workloads
description: "High-throughput OpenAI-compatible LLM and agent serving on AMD GPUs with vLLM (RDNA 3/4, Strix Halo gfx1151, CDNA), SGLang (RadixAttention), and AMD ATOM."
order: 12
runme:
  version: v3
skipPrompts: true
---

# LLM Serving (`vLLM`, `SGLang` & `AMD ATOM`)

For continuous batching, PagedAttention, FP8 KV caches, tool-calling and reasoning parsers, and 32K–128K+ agent contexts on AMD hardware, run **vLLM**, **SGLang**, or **AMD ATOM** inside rootless **Podman + CDI**.

## Pick the Right Image for Your GPU Architecture

| GPU Family | Recommended Image |
| --- | --- |
| **General ROCm 7.2** | `docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72` |
| **RDNA 3 (`gfx1100` / `gfx1101` / `gfx1102`)** | `docker.io/rocm/vllm:rocm7.13.0_gfx110X-all_ubuntu24.04_py3.13_pytorch_2.10.0_vllm_0.19.1` |
| **RDNA 4 (`gfx1200` / `gfx1201`)** | `docker.io/rocm/vllm:rocm7.13.0_gfx120X-all_ubuntu24.04_py3.13_pytorch_2.10.0_vllm_0.19.1` |
| **Strix Halo UMA (`gfx1151`)** | `docker.io/rocm/vllm:rocm7.13.0_gfx1151_ubuntu24.04_py3.13_pytorch_2.10.0_vllm_0.19.1` |
| **Instinct MI300X / MI325X (`gfx942`)** | `docker.io/lmsysorg/sglang:v1.0.0-rocm724-mi30x` or `docker.io/rocm/atom:rocm7.2.4_ubuntu24.04_py3.12_pytorch_release_2.10.0_atom0.1.4` |
| **Instinct MI350X / MI355X (`gfx950`)** | `docker.io/lmsysorg/sglang:v1.0.0-rocm724-mi35x` or `docker.io/rocm/atom:rocm7.2.4_ubuntu24.04_py3.12_pytorch_release_2.10.0_atom0.1.4` |

> **Info**
>
> Upstream architecture-specific `rocm/vllm` tags (`rocm7.13.0_*`) ship a self-contained userspace runtime and currently use Ubuntu 24.04 bases (`ubuntu24.04`) — they run cleanly over the host `amdgpu` kernel driver and do not need to match the host `amd-rocm` sysext's `7.2.4` patch version.

## Verify Container Manifests & Quadlet Syntax (CI)

```bash {"name":"vllm-ci-manifests","tag":"ci,vllm","interactive":"false"}
for img in \
  docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72 \
  docker.io/rocm/vllm:rocm7.13.0_gfx110X-all_ubuntu24.04_py3.13_pytorch_2.10.0_vllm_0.19.1 \
  docker.io/rocm/vllm:rocm7.13.0_gfx120X-all_ubuntu24.04_py3.13_pytorch_2.10.0_vllm_0.19.1 \
  docker.io/rocm/vllm:rocm7.13.0_gfx1151_ubuntu24.04_py3.13_pytorch_2.10.0_vllm_0.19.1 \
  docker.io/lmsysorg/sglang:v1.0.0-rocm724-mi30x \
  docker.io/lmsysorg/sglang:v1.0.0-rocm724-mi35x \
  docker.io/rocm/atom:rocm7.2.4_ubuntu24.04_py3.12_pytorch_release_2.10.0_atom0.1.4; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

Validate the single-GPU vLLM ROCm Podman Quadlet unit:

```bash {"name":"vllm-quadlet-dryrun","tag":"ci,vllm","interactive":"false"}
if [ ! -x /usr/libexec/podman/quadlet ]; then
  echo "quadlet binary not present; skipping dryrun"
  exit 0
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/vllm-rocm.container" <<'EOF'
[Unit]
Description=vLLM ROCm OpenAI-Compatible Server
After=network-online.target

[Container]
Image=docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72
AddDevice=amd.com/gpu=all
GroupAdd=keep-groups
PodmanArgs=--ipc=host --ulimit memlock=-1 --ulimit stack=67108864
PublishPort=127.0.0.1:8000:8000
Volume=%h/.cache/huggingface:/root/.cache/huggingface
Volume=%h/.cache/miopen/db:/root/.config/miopen
Volume=%h/.cache/miopen/cache:/root/.cache/miopen
Volume=%h/.cache/triton:/root/.triton
Exec=Qwen/Qwen3-8B --host 0.0.0.0 --port 8000 --gpu-memory-utilization 0.80 --max-model-len 32768 --enable-auto-tool-choice --tool-call-parser hermes --reasoning-parser qwen3

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
XDG_CONFIG_HOME="$tmp" QUADLET_UNIT_DIRS="$tmp" /usr/libexec/podman/quadlet --user --dryrun >/dev/null
echo "vLLM ROCm Quadlet dry-run OK"
```

## Single-GPU Smoke Test

```bash {"name":"vllm-gpu-smoke","tag":"gpu-smoke,vllm","interactive":"false"}
podman run --rm --entrypoint python3 \
  --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72 \
  -c "import torch, vllm; assert torch.cuda.is_available(); print('vLLM', vllm.__version__, 'HIP:', torch.version.hip, 'GPU:', torch.cuda.get_device_name(0))"
```

## Launch vLLM Server

Keep `--gpu-memory-utilization` around `0.75–0.80` on Wayland desktop workstations and unified-memory Strix Halo systems so your compositor stays responsive:

```bash {"name":"vllm-serve-local","tag":"vllm","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/.cache/huggingface" "$HOME/.cache/miopen/db" "$HOME/.cache/miopen/cache" "$HOME/.cache/triton"
podman run --rm \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host --ulimit memlock=-1 --ulimit stack=67108864 \
  -p 127.0.0.1:8000:8000 \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  -v "$HOME/.cache/miopen/db":/root/.config/miopen \
  -v "$HOME/.cache/miopen/cache":/root/.cache/miopen \
  -v "$HOME/.cache/triton":/root/.triton \
  docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72 \
  Qwen/Qwen3-8B \
    --host 0.0.0.0 --port 8000 \
    --gpu-memory-utilization 0.80 \
    --max-model-len 32768 \
    --enable-auto-tool-choice \
    --tool-call-parser hermes \
    --reasoning-parser qwen3
```

## Launch SGLang (RadixAttention Prefix Caching)

Pick **SGLang** for multi-turn coding agents and structured JSON loops where **RadixAttention** prefix caching cuts time-to-first-token (TTFT) across shared conversation history:

```bash {"name":"sglang-serve-mi30x","tag":"vllm","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/.cache/huggingface" "$HOME/.cache/triton"
podman run --rm \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host --ulimit memlock=-1 \
  -p 127.0.0.1:30000:30000 \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  -v "$HOME/.cache/triton":/root/.triton \
  docker.io/lmsysorg/sglang:v1.0.0-rocm724-mi30x \
  python3 -m sglang.launch_server \
    --model-path Qwen/Qwen3-8B \
    --host 0.0.0.0 --port 30000 \
    --mem-fraction-static 0.80 \
    --context-length 32768 \
    --tool-call-parser qwen25 \
    --reasoning-parser qwen3
```

## AMD ATOM (`rocm/atom` & `vllm-atom` Plugin)

**AMD ATOM** (*AITER Optimized Model*) is AMD's lightweight, compiler-grade LLM inference engine — built directly on **AITER** kernels (`ROCm_AITER_FA`, `ROCm_AITER_MLA`, fused MoE and speculative decoding paths). It runs either as a **standalone OpenAI-compatible server** or as the **`vllm-atom` plugin backend** inside vLLM:

```bash {"name":"atom-inspect-shell","tag":"vllm","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host --ulimit memlock=-1 \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  docker.io/rocm/atom:rocm7.2.4_ubuntu24.04_py3.12_pytorch_release_2.10.0_atom0.1.4 bash
```

## Further Reading

- [vLLM on AMD ROCm](https://docs.vllm.ai/en/latest/getting_started/installation/gpu.html#amd-rocm)
- [AMD ROCm AI Ecosystem — vLLM & SGLang](https://rocm.docs.amd.com/projects/ai-ecosystem/en/latest/inference/vllm.html)
- [SGLang Documentation](https://docs.sglang.ai/)
