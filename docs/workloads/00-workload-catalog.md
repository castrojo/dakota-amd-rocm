---
title: Workload Catalog
section: Hero Workloads
description: "Complete AMD ROCm 7.2.4 Hero Workloads portfolio matching every workstation AI, media, HPC, profiling, and agent pillar on Project Bluefin."
order: 10
runme:
  version: v3
skipPrompts: true
---

# Hero Workload Catalog

Every major pillar of the **AMD ROCm 7.2.4** workstation and datacenter ecosystem has a dedicated, **Runme-testable** page tuned for **Project Bluefin** using rootless **Podman + CDI**, **Podman Quadlets**, and **Homebrew**.

## Portfolio Matrix

| Workload Page | AMD ROCm Portfolio Pillar | Primary Tools / Verified Container Images | Typical VRAM / UMA Tier | Runme Tag |
| --- | --- | --- | --- | --- |
| [Local AI & Coding Agents](01-local-ai-llmman.md) | Local LLM Runtime & Agent CLI | `llmman` (preinstalled, port `17434`), `ghcr.io/ggml-org/llama.cpp:server-rocm`, `ghcr.io/open-webui/open-webui:main` | 8–128 GB | `llmman` |
| [LLM Serving (vLLM, SGLang & ATOM)](02-llm-serving-vllm-sglang.md) | High-Throughput Agent Serving | `docker.io/vllm/vllm-openai-rocm:v0.33.0-rocm72`, `docker.io/rocm/vllm:*gfx110X/gfx120X/gfx1151*`, `docker.io/lmsysorg/sglang:v1.0.0-rocm724-*`, `docker.io/rocm/atom:*` | 16–192+ GB | `vllm` |
| [PyTorch, Unsloth, GRPO & Primus](03-pytorch-finetuning-primus.md) | Fine-Tuning, RLVR & Training | `docker.io/unsloth/unsloth-rocm:latest`, `docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0`, `docker.io/rocm/primus:latest`, `docker.io/rocm/megatron-lm:latest` | 12–192+ GB | `pytorch` |
| [MIGraphX, ONNX & Quark](04-migraphx-onnx-quark.md) | Graph Optimization & Quantization | `docker.io/rocm/migraphx-ci-ubuntu:latest`, `docker.io/rocm/onnxruntime:rocm7.2.4_ub24.04_ort1.23_torch2.10.0`, `amd-quark` (FP8/INT4/MXFP4), **AMD ATOM** | 8–48+ GB | `migraphx` |
| [Generative Media & Multimodal](05-generative-media-multimodal.md) | Video, Image, Voice AI & VLMs | ComfyUI Quadlet (FLUX, LTX-2.x, Wan 2.2), Whisper ROCm, `ghcr.io/remsky/kokoro-fastapi-cpu:latest`, Chatterbox TTS, Qwen3-VL | 16–128 GB | `multimodal` |
| [ROCm-DS, JAX & Scientific HPC](06-rocm-ds-jax-hpc.md) | Data Science, XLA & HPC Math | **ROCm-DS** (`hipDF`/`hipGraph`/`hipMM`/`hipRAFT`), `docker.io/rocm/jax:rocm10.2.0_ubuntu26.04_py3.14_jax_release_0.11.2`, MaxText, `docker.io/rocm/dev-ubuntu-26.04:7.14.1-full` | 8–96+ GB | `rocm-ds` |
| [HIP Kernels, Triton & rocprof](07-hip-kernels-rocprof.md) | HIP C++, HIPIFY, AITER & Profiling | `hipcc`, `hipify-perl`/`hipify-clang`, `@triton.jit`, Composable Kernel, AITER, `rocgdb`, `rocprofv3`, `rocprof-compute`, `rocprof-systems` | Any ROCm GPU | `hip` |
| [Life Sciences, Creative & Robotics](08-life-sciences-creative-robotics.md) | ROCm-LS, Creative Apps & Sim | **ROCm-LS** (`hipCIM` / MONAI), AlphaFold/OpenFold, Blender Cycles HIP, darktable OpenCL (`amdocl64.icd`), MuJoCo MJX, ROS 2 | 12–128 GB | `domain-sdks` |
| [AMD SMI, Observability & LACT](09-amdsmi-observability-lact.md) | Telemetry, Power Limits & Partitioning | `amd-rocm-status`, `amd-smi`, `amdgpu_top`, `lactd` + GUI Flatpak, `amd-device-metrics-exporter.container` (port `5000`), Instinct SPX/DPX/QPX/CPX | Any ROCm GPU | `amdsmi` |
| [Autonomous Agents & Private RAG](10-autonomous-agents-rag.md) | Sandboxed Agents & Doc RAG | Standalone **OpenShell** companion sysext, `quay.io/docling-project/docling-serve-cpu:latest`, `docker.io/qdrant/qdrant:latest` | 8–32+ GB | `agents-rag` |

## Cross-Stack Equivalence at a Glance

| Workload Pillar | AMD ROCm 7.2.4 Stack |
| --- | --- |
| **Compute API / Portability** | HIP (`libamdhip64`), HSA (`libhsa-runtime64`), HIPIFY (`hipify-perl` / `hipify-clang`) |
| **LLM Inference & Optimization** | vLLM ROCm, SGLang ROCm, **AMD ATOM** + AITER, MIGraphX, ONNX Runtime ROCm, **AMD Quark** |
| **Fine-Tuning & Pretraining** | Unsloth ROCm (LoRA/QLoRA/GRPO), PyTorch ROCm, **AMD Primus**, Megatron-LM, JAX MaxText |
| **Collectives & Interconnect** | RCCL over XGMI / Infinity Fabric |
| **Data Science & Life Science** | **ROCm-DS** (`hipDF`, `hipGraph`, `hipMM`, `hipRAFT`) & **ROCm-LS** (`hipCIM`, MONAI) |
| **Debugging & Profiling** | `rocgdb`, GPU ASan, `rocprofv3`, `rocprof-compute`, `rocprof-systems` |
| **Telemetry & GPU Control** | `amd-smi`, `amdgpu_top`, `lactd` / LACT GUI, `rocm/device-metrics-exporter` |

## Choosing a Workload by VRAM / UMA Tier

| Hardware / Memory Tier | Recommended Starting Point |
| --- | --- |
| **8–16 GB (RX 7600/7700/7800 XT, RX 9060 XT)** | `llmman launch` & `llama.cpp` quantized 7B–14B models, OpenShell + Docling/Qdrant RAG, Kokoro TTS, HIP/Triton kernels, `hipDF` |
| **24–32 GB (RX 7900 XTX, RX 9070 XT, R9700, W7800)** | 27B–35B dense/MoE models in `vLLM` / `llama.cpp` (FP8/Q4), Unsloth ROCm QLoRA/GRPO, ComfyUI with FLUX & quantized LTX-2.x / Wan 2.2, Blender Cycles HIP |
| **48–128+ GB (W7900, Strix Halo 128 GB UMA, Instinct MI300X/MI355X)** | 70B+ & large MoE reasoning models with 32K–128K contexts, `vLLM` (`gfx1151` / CDNA), SGLang, **AMD ATOM**, full Wan 2.2 / LTX-2.x pipelines, Primus, ROCm-LS |

Run any workload cell with [Testing with Runme](../09-testing-with-runme.md) (`ci`, `sysext-smoke`, `gpu-smoke`, or per-workload tag).
