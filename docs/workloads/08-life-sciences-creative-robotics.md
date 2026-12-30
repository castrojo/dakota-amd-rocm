---
title: "Life Sciences, Creative & Robotics"
section: Hero Workloads
description: "AMD ROCm-LS (hipCIM & MONAI), protein modeling, creative workstation apps (Blender Cycles HIP, darktable OpenCL, DaVinci Resolve), and robotics simulation (MuJoCo MJX, ROS 2)."
order: 18
runme:
  version: v3
skipPrompts: true
---

# Life Sciences, Creative & Robotics

Beyond LLMs and HPC, AMD GPUs on Project Bluefin accelerate **digital pathology and medical AI (`ROCm-LS`)**, **GPU-rendered creative desktop applications** (via the host sysext's HIP and OpenCL ICD), and **physics/robotics simulation**.

## Verify Container Manifests (CI)

```bash {"name":"domain-sdks-ci-manifests","tag":"ci,domain-sdks","interactive":"false"}
for img in \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  docker.io/rocm/jax:rocm10.2.0_ubuntu26.04_py3.14_jax_release_0.11.2; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

## Single-GPU Smoke Test (Host OpenCL & HIP Readiness)

```bash {"name":"domain-sdks-gpu-smoke","tag":"gpu-smoke,domain-sdks","interactive":"false"}
clinfo --list
rocm_agent_enumerator
```

## AMD ROCm-LS (Life Science Toolkit)

[**ROCm-LS**](https://rocm.docs.amd.com/) brings GPU-accelerated biomedical imaging and clinical AI workflows to AMD Instinct and workstation GPUs:

- **`hipCIM`**: GPU-accelerated multidimensional image processing and digital pathology for gigapixel whole-slide TIFF images (geometric transforms, filtering, denoising, color conversion).
- **MONAI on ROCm**: PyTorch-based medical imaging deep learning training and inference powered by `hipCIM` and `rocm/pytorch`.
- **Structural Biology**: OpenFold, AlphaFold, and Boltz run natively on `docker.io/rocm/pytorch` and `docker.io/rocm/jax`.

## Creative Workstation Apps (Blender, darktable, DaVinci Resolve)

Because `dakota-amd-rocm` ships `libamdhip64.so`, `DEVICE_LIB_PATH`, and `amdocl64.icd` inside `/usr`, desktop creative tools gain GPU compute acceleration without touching `/etc`:

| Application | Backend | Notes on Project Bluefin |
| --- | --- | --- |
| **Blender** | Cycles **HIP** / **HIP-RT** | Install from Flathub (`org.blender.Blender`); enable HIP in *Preferences → System → Cycles Render Devices* |
| **darktable** | **OpenCL** (`amdocl64.icd`) | Uses `/usr/lib/x86_64-linux-gnu/GL/default/OpenCL/vendors/amdocl64.icd` automatically |
| **DaVinci Resolve** | **OpenCL** | Verify host platform appears in `clinfo --list` before launching Resolve in a container |

## Robotics & Physics Simulation

| Stack | Recommended Base Image | Notes |
| --- | --- | --- |
| **MuJoCo MJX** | `docker.io/rocm/jax:rocm10.2.0_ubuntu26.04_py3.14_jax_release_0.11.2` | Batched GPU physics & RL training via XLA on ROCm |
| **PyTorch RL / Vision** | `docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0` | Policy training, sim-to-real vision encoders |
| **ROS 2** | Rootless Podman container | Pass `--device amd.com/gpu=all --group-add keep-groups` and `--network=host` for DDS discovery |

```bash {"name":"domain-sdks-jax-shell","tag":"domain-sdks","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/jax:rocm10.2.0_ubuntu26.04_py3.14_jax_release_0.11.2 bash
```

## Further Reading

- [AMD ROCm Life Science Toolkit (`hipCIM` / MONAI)](https://github.com/ROCm/hipCIM)
- [Blender Cycles HIP Requirements](https://docs.blender.org/manual/en/latest/render/cycles/gpu_rendering.html)
- [MuJoCo MJX Documentation](https://mujoco.readthedocs.io/en/stable/mjx.html)
