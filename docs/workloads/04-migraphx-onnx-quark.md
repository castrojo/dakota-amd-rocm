---
title: "MIGraphX, ONNX & Quark"
section: Hero Workloads
description: "Optimize and quantize models for low-latency AMD inference with MIGraphX (MXFP8/MXFP4), ONNX Runtime ROCm, and AMD Quark PTQ/QAT."
order: 14
runme:
  version: v3
skipPrompts: true
---

# MIGraphX, ONNX Runtime & AMD Quark

**MIGraphX** is AMD's graph-optimization compiler (supporting FP16, INT8, **MXFP8**, and **MXFP4**, with reduced copy overhead in ROCm 7.2.4). Pair it with **ONNX Runtime ROCm** for portable serving and **AMD Quark** for FP8/INT8/INT4/MXFP4 quantization — or reach for [**AMD ATOM**](02-llm-serving-vllm-sglang.md) for LLM serving acceleration.

## Verify Container Manifests (CI)

```bash {"name":"migraphx-ci-manifests","tag":"ci,migraphx","interactive":"false"}
for img in \
  docker.io/rocm/onnxruntime:rocm7.2.4_ub24.04_ort1.23_torch2.10.0 \
  docker.io/rocm/migraphx-ci-ubuntu:latest; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

## Single-GPU Smoke Test (ONNX Runtime Execution Providers)

```bash {"name":"migraphx-gpu-smoke","tag":"gpu-smoke,migraphx","interactive":"false"}
podman run --rm -i --device amd.com/gpu=all --group-add keep-groups \
  docker.io/rocm/onnxruntime:rocm7.2.4_ub24.04_ort1.23_torch2.10.0 \
  python3 - <<'EOF'
import onnxruntime as ort
providers = ort.get_available_providers()
print("ONNX Runtime:", ort.__version__)
print("Available providers:", providers)
assert any(p in providers for p in ("ROCMExecutionProvider", "MIGraphXExecutionProvider")), providers
EOF
```

## Compile & Benchmark Models with MIGraphX

Use `migraphx-driver` inside the MIGraphX container to fuse graphs, calibrate INT8/FP8/MXFP4, and measure kernel latency:

```bash {"name":"migraphx-shell","tag":"migraphx","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/migraphx-ci-ubuntu:latest bash
# Inside container (when an ONNX model is present):
# migraphx-driver perf model.onnx --gpu --fp16
```

## Quantize LLMs & Vision Models with AMD Quark

**AMD Quark** (`amd-quark`) provides PyTorch and ONNX post-training quantization (PTQ) and quantization-aware training (QAT) — including FP8 E4M3, INT8, INT4-AWQ, and **MXFP4** formats consumed directly by vLLM ROCm and SGLang:

```bash {"name":"quark-install-in-container","tag":"migraphx","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host \
  -v "$PWD":/workspace -w /workspace \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 bash
# Inside container:
# pip install --no-cache-dir amd-quark
# python3 -c "import quark; print('Quark ready:', quark.__version__)"
```

## Further Reading

- [AMDMIGraphX Documentation](https://rocm.docs.amd.com/projects/AMDMIGraphX/en/latest/)
- [AMD Quark Documentation](https://quark.docs.amd.com/)
- [ONNX Runtime ROCm Execution Provider](https://onnxruntime.ai/docs/execution-providers/ROCm-ExecutionProvider.html)
- [AMD ATOM & vLLM Serving](02-llm-serving-vllm-sglang.md)
