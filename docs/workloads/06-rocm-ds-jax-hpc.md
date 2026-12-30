---
title: "ROCm-DS, JAX & Scientific HPC"
section: Hero Workloads
description: "GPU-accelerated data science with AMD ROCm-DS (hipDF, hipGraph, hipMM, hipRAFT), JAX / MaxText on ROCm 7.2.4, and scientific HPC math & OpenMP offload."
order: 16
runme:
  version: v3
skipPrompts: true
---

# ROCm-DS, JAX & Scientific HPC

Accelerate tabular analytics, graph algorithms, XLA workloads, and scientific simulation on AMD GPUs with **ROCm-DS**, **JAX on ROCm**, and the complete **ROCm 7.2.4** math & compiler stack.

## Verify Container Manifests (CI)

```bash {"name":"rocm-ds-ci-manifests","tag":"ci,rocm-ds","interactive":"false"}
for img in \
  docker.io/rocm/jax:rocm10.2.0_ubuntu26.04_py3.14_jax_release_0.11.2 \
  docker.io/rocm/jax-training:maxtext-v26.9-jax0.12.0-te2.19.0 \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

## Single-GPU Smoke Test (JAX on ROCm XLA)

```bash {"name":"rocm-ds-gpu-smoke","tag":"gpu-smoke,rocm-ds","interactive":"false"}
podman run --rm -i --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  docker.io/rocm/jax:rocm10.2.0_ubuntu26.04_py3.14_jax_release_0.11.2 \
  python3 - <<'EOF'
import jax, jax.numpy as jnp
devs = jax.devices()
print("JAX:", jax.__version__, "Devices:", devs)
assert any(d.platform == "gpu" for d in devs), f"No ROCm GPU device found: {devs}"
x = jnp.ones((1024, 1024), dtype=jnp.float32)
print("JAX matmul sum:", float((x @ x).sum()))
EOF
```

## AMD ROCm-DS (Data Science Toolkit)

[**ROCm-DS**](https://github.com/ROCm/rocm-ds) brings familiar PyData and graph-analytics APIs to AMD GPUs via HIP:

| Library | Purpose |
| --- | --- |
| **`hipDF`** | GPU DataFrame library (Apache Arrow columnar format) with Pandas-like API & zero-code-change acceleration |
| **`hipGRAPH`** | Graph analytics (centrality, community detection, traversal) backed by `rocGRAPH` |
| **`hipMM`** | Pooled GPU memory manager reducing allocation overhead |
| **`hipRAFT`** | Reusable GPU primitives for clustering, nearest neighbors, and linear algebra |

Launch a ROCm-DS / Python data-science shell using the complete ROCm 7.2.4 developer container:

```bash {"name":"rocm-ds-dev-shell","tag":"rocm-ds","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full bash
```

## JAX MaxText (Large-Scale XLA Training)

For distributed JAX/MaxText pretraining and Transformer Engine benchmarks on Instinct accelerators:

```bash {"name":"rocm-jax-maxtext-shell","tag":"rocm-ds","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  --ulimit memlock=-1 \
  -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/jax-training:maxtext-v26.9-jax0.12.0-te2.19.0 bash
```

## Scientific HPC Math Libraries & OpenMP GPU Offload

`docker.io/rocm/dev-ubuntu-26.04:7.14.1-full` includes AMD's full math and communication stack: **`hipBLASLt`**, **`rocBLAS`**, **`hipFFT`**, **`hipSOLVER`**, **`hipSPARSE`**, **`hipRAND`**, **`RCCL`** (over XGMI / Infinity Fabric), and **`amdclang++`** with OpenMP GPU offload (`-fopenmp --offload-arch=gfx1100`).

Compile and run a minimal OpenMP offload check inside the container:

```bash {"name":"rocm-hpc-openmp","tag":"rocm-ds","excludeFromRunAll":"true","interactive":"false"}
podman run --rm --device amd.com/gpu=all --group-add keep-groups \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full \
  bash -c '
    ARCH="$(rocm_agent_enumerator | grep -m1 "^gfx")"
    cat > /tmp/omp_check.cpp <<EOF
#include <cstdio>
#include <omp.h>
int main() {
  int n = 1024, sum = 0;
  #pragma omp target teams distribute parallel for map(tofrom:sum) reduction(+:sum)
  for (int i = 0; i < n; ++i) sum += 1;
  printf("OpenMP offload (%s) sum=%d\n", "${ARCH}", sum);
  return sum == n ? 0 : 1;
}
EOF
    /opt/rocm/llvm/bin/amdclang++ -O2 -fopenmp --offload-arch="$ARCH" /tmp/omp_check.cpp -o /tmp/omp_check && /tmp/omp_check
  '
```

Major HPC simulation codes with native ROCm backends include **GROMACS**, **LAMMPS**, **OpenMM**, **NAMD**, and **OpenFOAM**.

## Further Reading

- [AMD ROCm-DS (Data Science Toolkit)](https://github.com/ROCm/rocm-ds)
- [JAX on AMD ROCm](https://rocm.docs.amd.com/projects/ai-ecosystem/en/latest/frameworks/jax/install.html)
- [ROCm Math Libraries & RCCL](https://rocm.docs.amd.com/)
