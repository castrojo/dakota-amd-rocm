---
title: "PyTorch, Unsloth, GRPO & Primus"
section: Hero Workloads
description: "Single-GPU fine-tuning and GRPO/RLVR post-training with Unsloth ROCm, PyTorch BF16/FP16 hipBLASLt benchmarking, JupyterLab, and AMD Primus / Megatron-LM."
order: 13
runme:
  version: v3
skipPrompts: true
---

# PyTorch, Unsloth, GRPO & Primus

For single-GPU workstation fine-tuning, **Unsloth ROCm** is the fastest starting point (low VRAM usage via patched 4-bit paths and custom Triton kernels for LoRA, QLoRA, VLM, and GRPO/RLVR). **ROCm PyTorch** anchors general deep learning, and **AMD Primus** + **Megatron-LM** handle multi-node foundation model training.

## Verify Container Manifests & Quadlet Syntax (CI)

```bash {"name":"pytorch-ci-manifests","tag":"ci,pytorch","interactive":"false"}
for img in \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  docker.io/unsloth/unsloth-rocm:latest \
  docker.io/rocm/primus:latest \
  docker.io/rocm/megatron-lm:latest; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

Validate the Unsloth ROCm Quadlet unit:

```bash {"name":"unsloth-quadlet-dryrun","tag":"ci,pytorch","interactive":"false"}
if [ ! -x /usr/libexec/podman/quadlet ]; then
  echo "quadlet binary not present; skipping dryrun"
  exit 0
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/unsloth-rocm.container" <<'EOF'
[Unit]
Description=Unsloth ROCm Fine-Tuning & GRPO Workspace
After=network-online.target

[Container]
Image=docker.io/unsloth/unsloth-rocm:latest
AddDevice=amd.com/gpu=all
GroupAdd=keep-groups
PodmanArgs=--ipc=host --ulimit memlock=-1 --ulimit stack=67108864
PublishPort=127.0.0.1:8888:8888
Volume=%h/unsloth-workspace:/workspace
Volume=%h/.cache/huggingface:/workspace/.cache/huggingface
Volume=%h/.cache/miopen/db:/root/.config/miopen
Volume=%h/.cache/miopen/cache:/root/.cache/miopen
Volume=%h/.cache/triton:/workspace/.cache/triton

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
XDG_CONFIG_HOME="$tmp" QUADLET_UNIT_DIRS="$tmp" /usr/libexec/podman/quadlet --user --dryrun >/dev/null
echo "Unsloth ROCm Quadlet dry-run OK"
```

## Single-GPU Smoke Test (ROCm PyTorch & BF16 GEMM)

```bash {"name":"pytorch-gpu-smoke","tag":"gpu-smoke,pytorch","interactive":"false"}
podman run --rm -i --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  python3 - <<'EOF'
import time, torch
assert torch.cuda.is_available(), "ROCm HIP device not available"
print("PyTorch:", torch.__version__, "HIP:", torch.version.hip)
print("GPU:", torch.cuda.get_device_name(0))
dtype = torch.bfloat16 if torch.cuda.is_bf16_supported() else torch.float16
a = torch.randn(2048, 2048, device="cuda", dtype=dtype)
b = torch.randn(2048, 2048, device="cuda", dtype=dtype)
torch.cuda.synchronize()
t0 = time.perf_counter()
c = a @ b
torch.cuda.synchronize()
dt = (time.perf_counter() - t0) * 1000
print(f"{dtype} 2048x2048 matmul OK in {dt:.2f} ms (shape={tuple(c.shape)})")
EOF
```

> **Note**
>
> On ROCm, PyTorch keeps the `torch.cuda.*` API namespace for portability — verify AMD execution by checking `torch.version.hip` (non-`None`).

## Unsloth ROCm (LoRA, QLoRA & GRPO/RLVR)

Deploy `docker.io/unsloth/unsloth-rocm:latest` with persistent Hugging Face, MIOpen, and Triton caches:

```bash {"name":"unsloth-rocm-shell","tag":"pytorch","excludeFromRunAll":"true","interactive":"true"}
mkdir -p "$HOME/unsloth-workspace" "$HOME/.cache/huggingface" "$HOME/.cache/miopen/db" "$HOME/.cache/miopen/cache" "$HOME/.cache/triton"
podman run --rm -it \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host --ulimit memlock=-1 --ulimit stack=67108864 \
  -p 127.0.0.1:8888:8888 \
  -v "$HOME/unsloth-workspace":/workspace -w /workspace \
  -v "$HOME/.cache/huggingface":/workspace/.cache/huggingface \
  -v "$HOME/.cache/miopen/db":/root/.config/miopen \
  -v "$HOME/.cache/miopen/cache":/root/.cache/miopen \
  -v "$HOME/.cache/triton":/workspace/.cache/triton \
  docker.io/unsloth/unsloth-rocm:latest bash
```

Verify Unsloth and TRL's `GRPOTrainer` inside the container:

```bash {"name":"unsloth-grpo-check","tag":"pytorch","excludeFromRunAll":"true","interactive":"false"}
podman run --rm -i --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  docker.io/unsloth/unsloth-rocm:latest \
  python3 - <<'EOF'
import torch, unsloth
from trl import GRPOConfig, GRPOTrainer
print("Unsloth:", unsloth.__version__, "HIP:", torch.version.hip, "GPU:", torch.cuda.get_device_name(0))
print("GRPO ready:", GRPOTrainer.__name__, GRPOConfig.__name__)
EOF
```

## Interactive ROCm PyTorch JupyterLab

```bash {"name":"pytorch-jupyterlab","tag":"pytorch","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/.cache/huggingface" "$HOME/.cache/miopen/db" "$HOME/.cache/miopen/cache" "$HOME/.cache/triton"
podman run --rm \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host \
  -p 127.0.0.1:8888:8888 \
  -v "$PWD":/workspace -w /workspace \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  -v "$HOME/.cache/miopen/db":/root/.config/miopen \
  -v "$HOME/.cache/miopen/cache":/root/.cache/miopen \
  -v "$HOME/.cache/triton":/root/.triton \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  bash -euo pipefail -c 'command -v jupyter >/dev/null || pip install --no-cache-dir jupyterlab; exec jupyter lab --ip=0.0.0.0 --port=8888 --no-browser --allow-root'
```

## AMD Primus & Megatron-LM (Cluster-Scale Pretraining)

**AMD Primus** is AMD's YAML-driven foundation-model training framework supporting Megatron-LM and TorchTitan backends on Instinct clusters (AMD's direct counterpart to enterprise training suites):

```bash {"name":"primus-interactive-shell","tag":"pytorch","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host --ulimit memlock=-1 \
  -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/primus:latest bash
```

## Further Reading

- [PyTorch on AMD ROCm](https://rocm.docs.amd.com/projects/ai-ecosystem/en/latest/frameworks/pytorch/install.html)
- [Unsloth ROCm Documentation](https://docs.unsloth.ai/)
- [AMD Primus Documentation](https://amd-ai-academy.github.io/)
