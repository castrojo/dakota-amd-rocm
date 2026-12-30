---
title: Generative Media & Multimodal
section: Hero Workloads
description: "ComfyUI Quadlet on ROCm PyTorch (FLUX, LTX-2.x, Wan 2.2) with CUDA-wheel drift protection, MIOpen/AOTriton caches, Strix Halo UMA tips, Voice AI, and VLMs."
order: 15
runme:
  version: v3
skipPrompts: true
---

# Generative Media & Multimodal

Run open-weight image, video, speech, and vision-language pipelines on AMD GPUs inside rootless **Podman + CDI** using **ROCm 7.2.4 PyTorch**, **ComfyUI**, **Whisper**, **Kokoro TTS**, and **vLLM**.

## Verify Container Manifests & Quadlet Syntax (CI)

```bash {"name":"multimodal-ci-manifests","tag":"ci,multimodal","interactive":"false"}
for img in \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72 \
  ghcr.io/remsky/kokoro-fastapi-cpu:latest; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

Validate the persistent ComfyUI ROCm Quadlet unit:

```bash {"name":"comfyui-rocm-quadlet-dryrun","tag":"ci,multimodal","interactive":"false"}
if [ ! -x /usr/libexec/podman/quadlet ]; then
  echo "quadlet binary not present; skipping dryrun"
  exit 0
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/comfyui-rocm.container" <<'EOF'
[Unit]
Description=ComfyUI ROCm Image and Video Generation Server
After=network-online.target

[Container]
Image=docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0
AddDevice=amd.com/gpu=all
GroupAdd=keep-groups
PodmanArgs=--ipc=host --ulimit memlock=-1
Environment=TORCH_ROCM_AOTRITON_ENABLE_EXPERIMENTAL=1
Environment=MIOPEN_USER_DB_PATH=/root/.config/miopen
Environment=MIOPEN_CUSTOM_CACHE_DIR=/root/.cache/miopen
PublishPort=127.0.0.1:8188:8188
Volume=%h/comfyui:/workspace
Volume=%h/.cache/miopen/db:/root/.config/miopen
Volume=%h/.cache/miopen/cache:/root/.cache/miopen
Volume=%h/.cache/triton:/root/.triton
WorkingDir=/workspace
Exec=/workspace/.venv/bin/python3 main.py --listen 0.0.0.0 --port 8188

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
XDG_CONFIG_HOME="$tmp" QUADLET_UNIT_DIRS="$tmp" /usr/libexec/podman/quadlet --user --dryrun >/dev/null
echo "ComfyUI ROCm Quadlet dry-run OK"
```

## Single-GPU Smoke Test (AOTriton SDPA Attention)

```bash {"name":"multimodal-gpu-smoke","tag":"gpu-smoke,multimodal","interactive":"false"}
podman run --rm -i --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  -e TORCH_ROCM_AOTRITON_ENABLE_EXPERIMENTAL=1 \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  python3 - <<'EOF'
import torch, torch.nn.functional as F
assert torch.cuda.is_available(), "ROCm GPU unavailable"
q = torch.randn(1, 8, 256, 64, device="cuda", dtype=torch.float16)
k = torch.randn_like(q)
v = torch.randn_like(q)
out = F.scaled_dot_product_attention(q, k, v)
torch.cuda.synchronize()
print("ROCm SDPA multimodal smoke OK:", tuple(out.shape), "HIP:", torch.version.hip)
EOF
```

## ComfyUI: Image & Video Generation (FLUX, LTX-2.x, Wan 2.2)

| VRAM / UMA Tier | Recommended Local Workflows |
| --- | --- |
| **16–24 GB (RX 7900 XT/XTX, RX 9070 XT)** | **FLUX** (FP8/GGUF), compact **LTX-Video** & **Wan** with offloading |
| **32–48 GB (R9700, W7800/W7900)** | **LTX-2.x** & **Wan 2.2** image-to-video, fast FLUX LoRAs |
| **64–128 GB UMA (Strix Halo `gfx1151`)** | Full **FLUX** + **Wan 2.2** + **LTX-2.x** pipelines (pass `--disable-mmap` if model loading stalls over large UMA pools) |

> **Caution**
>
> **The #1 ComfyUI-on-ROCm pitfall (CUDA-wheel overwrite):** Custom nodes often list unpinned `torch` or `torchvision` in their `requirements.txt`, which silently replaces the container's ROCm PyTorch with a CUDA wheel and breaks GPU detection. Always create your venv with `--system-site-packages` **and** strip `torch` / `torchvision` / `torchaudio` lines before installing custom node dependencies.

### 1. One-Time ComfyUI Workspace Setup

```bash {"name":"multimodal-comfyui-setup","tag":"multimodal","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/comfyui" "$HOME/.cache/miopen/db" "$HOME/.cache/miopen/cache" "$HOME/.cache/triton"
if [ ! -d "$HOME/comfyui/.git" ]; then
  git clone https://github.com/comfyanonymous/ComfyUI.git "$HOME/comfyui"
fi
podman run --rm --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  -v "$HOME/comfyui":/workspace -w /workspace \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  bash -c '
    python3 -m venv --system-site-packages /workspace/.venv
    grep -viE "^(torch|torchvision|torchaudio)([<>=!~ ]|$)" requirements.txt > /tmp/reqs-no-torch.txt
    /workspace/.venv/bin/pip install --no-cache-dir -r /tmp/reqs-no-torch.txt
  '
```

### 2. Deploy ComfyUI as a Persistent Podman Quadlet

```bash {"name":"multimodal-comfyui-quadlet","tag":"multimodal","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/comfyui" "$HOME/.cache/miopen/db" "$HOME/.cache/miopen/cache" "$HOME/.cache/triton" "$HOME/.config/containers/systemd"
cat > "$HOME/.config/containers/systemd/comfyui-rocm.container" <<'EOF'
[Unit]
Description=ComfyUI ROCm Image and Video Generation Server
After=network-online.target

[Container]
Image=docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0
AddDevice=amd.com/gpu=all
GroupAdd=keep-groups
PodmanArgs=--ipc=host --ulimit memlock=-1
Environment=TORCH_ROCM_AOTRITON_ENABLE_EXPERIMENTAL=1
Environment=MIOPEN_USER_DB_PATH=/root/.config/miopen
Environment=MIOPEN_CUSTOM_CACHE_DIR=/root/.cache/miopen
PublishPort=127.0.0.1:8188:8188
Volume=%h/comfyui:/workspace
Volume=%h/.cache/miopen/db:/root/.config/miopen
Volume=%h/.cache/miopen/cache:/root/.cache/miopen
Volume=%h/.cache/triton:/root/.triton
WorkingDir=/workspace
Exec=/workspace/.venv/bin/python3 main.py --listen 0.0.0.0 --port 8188

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now comfyui-rocm.service
echo "ComfyUI available at http://127.0.0.1:8188"
```

> **Tip**
>
> **Strix Halo UMA (`gfx1151`) & cold-start tuning:** First-run AOTriton/MIOpen tuning can take several minutes; persisting **both** `~/.cache/miopen/db` (`MIOPEN_USER_DB_PATH`) and `~/.cache/miopen/cache` (`MIOPEN_CUSTOM_CACHE_DIR`) plus `~/.cache/triton` makes subsequent startups fast. On Strix Halo systems, append `--disable-mmap` to `Exec=` if loading large checkpoints is sluggish. For extra diffusion speedup, see AMD's **MIGraphX** ComfyUI extension.

## Local Voice AI (Whisper & Kokoro TTS)

### Speech-to-Text (`openai-whisper` on ROCm PyTorch)

```bash {"name":"multimodal-whisper-shell","tag":"multimodal","excludeFromRunAll":"true","interactive":"true"}
mkdir -p "$HOME/.cache/huggingface"
podman run --rm -it --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  -v "$PWD":/workspace -w /workspace \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 bash
# Inside container:
# pip install --no-cache-dir openai-whisper
```

### Text-to-Speech (`Kokoro` FastAPI)

Kokoro is a compact ~82M-parameter Apache-2.0 voice model that runs fast even on CPU, leaving 100% of your AMD GPU VRAM free for LLMs or ComfyUI. For zero-shot voice cloning, pair it with **Chatterbox TTS** inside the ROCm PyTorch container:

```bash {"name":"multimodal-kokoro-tts","tag":"multimodal","excludeFromRunAll":"true","interactive":"false"}
podman run --rm \
  -p 127.0.0.1:8880:8880 \
  ghcr.io/remsky/kokoro-fastapi-cpu:latest
```

## Vision-Language Models (VLM)

Serve `Qwen/Qwen3-VL-8B-Instruct` via vLLM ROCm:

```bash {"name":"multimodal-vlm-serve","tag":"multimodal","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/.cache/huggingface" "$HOME/.cache/triton"
podman run --rm \
  --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  -p 127.0.0.1:8000:8000 \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  -v "$HOME/.cache/triton":/root/.triton \
  docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72 \
  Qwen/Qwen3-VL-8B-Instruct \
    --host 0.0.0.0 --port 8000 \
    --gpu-memory-utilization 0.80 \
    --max-model-len 16384
```

## Further Reading

- [ComfyUI Repository](https://github.com/comfyanonymous/ComfyUI)
- [AMD ROCm ComfyUI & MIGraphX Guide](https://rocm.docs.amd.com/projects/ai-ecosystem/en/latest/)
- [Kokoro FastAPI Repository](https://github.com/remsky/Kokoro-FastAPI)
