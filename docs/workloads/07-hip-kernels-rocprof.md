---
title: "HIP Kernels, Triton & rocprof"
section: Hero Workloads
description: "Compile HIP C++ with hipcc, port CUDA with HIPIFY, write OpenAI Triton and Composable Kernel / AITER ops, debug with rocgdb, and profile with rocprofv3, rocprof-compute, and rocprof-systems."
order: 17
runme:
  version: v3
skipPrompts: true
---

# HIP Kernels, Triton & `rocprof`

The host `amd-rocm` sysext provides runtime execution (`libamdhip64`, `libhiprtc`, `comgr`, device bitcode). For full kernel engineering — `hipcc`, **HIPIFY**, **Composable Kernel**, **`rocgdb`**, **`rocprofv3`**, **`rocprof-compute`**, and **`rocprof-systems`** — launch `docker.io/rocm/dev-ubuntu-26.04:7.14.1-full` via rootless **Podman + CDI**.

## Verify Container Manifests (CI)

```bash {"name":"hip-ci-manifests","tag":"ci,hip","interactive":"false"}
for img in \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

## Verify Host HIP Runtime

```bash {"name":"hip-host-sysext-smoke","tag":"sysext-smoke,hip","interactive":"false"}
for lib in libamdhip64.so libhiprtc.so libamd_comgr.so libhsa-runtime64.so librocprofiler-register.so; do
  compgen -G "/usr/lib/x86_64-linux-gnu/${lib}*" >/dev/null || { echo "MISSING: $lib" >&2; exit 1; }
done
echo "DEVICE_LIB_PATH=${DEVICE_LIB_PATH:-unset}"
ls /usr/lib/amdgcn/bitcode | head -n 6
```

## Single-GPU Smoke Test (Compile & Run HIP SAXPY)

```bash {"name":"hip-saxpy-gpu-smoke","tag":"gpu-smoke,hip","interactive":"false"}
podman run --rm --device amd.com/gpu=all --group-add keep-groups \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full \
  bash -euo pipefail -c '
    cat > /tmp/saxpy.hip <<EOF
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <vector>
#include <hip/hip_runtime.h>

__global__ void saxpy(int n, float a, const float *x, float *y) {
  int i = blockIdx.x * blockDim.x + threadIdx.x;
  if (i < n) y[i] = a * x[i] + y[i];
}

int main() {
  auto ck = [](hipError_t e) {
    if (e != hipSuccess) {
      std::fprintf(stderr, "HIP error: %s\n", hipGetErrorString(e));
      std::exit(1);
    }
  };
  const int n = 1 << 16;
  std::vector<float> hx(n, 1.0f), hy(n, 2.0f);
  float *dx = nullptr, *dy = nullptr;
  ck(hipMalloc(&dx, n * sizeof(float)));
  ck(hipMalloc(&dy, n * sizeof(float)));
  ck(hipMemcpy(dx, hx.data(), n * sizeof(float), hipMemcpyHostToDevice));
  ck(hipMemcpy(dy, hy.data(), n * sizeof(float), hipMemcpyHostToDevice));
  hipLaunchKernelGGL(saxpy, dim3((n + 255) / 256), dim3(256), 0, 0, n, 2.0f, dx, dy);
  ck(hipDeviceSynchronize());
  ck(hipMemcpy(hy.data(), dy, n * sizeof(float), hipMemcpyDeviceToHost));
  ck(hipFree(dx));
  ck(hipFree(dy));
  float max_err = 0.0f;
  for (int i = 0; i < n; ++i) max_err = std::fmax(max_err, std::fabs(hy[i] - 4.0f));
  printf("HIP SAXPY max error: %f\n", max_err);
  return max_err < 1e-5f ? 0 : 1;
}
EOF
    hipcc -O2 -Wl,-rpath,/opt/rocm/lib /tmp/saxpy.hip -o /tmp/saxpy
    /tmp/saxpy
  '
```

## Port Existing CUDA Code with HIPIFY

Use **`hipify-perl`** (fast regex translator) or **`hipify-clang`** (full AST-accurate translator) inside the complete ROCm developer container:

```bash {"name":"hip-hipify-example","tag":"hip","excludeFromRunAll":"true","interactive":"false"}
podman run --rm -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full \
  bash -c 'command -v hipify-perl && command -v hipify-clang'
# Translate a file in-place preview:
# hipify-perl kernel.cu > kernel.hip
```

## Python GPU Kernels (`@triton.jit`, Composable Kernel & AITER)

Modern AI kernel engineers iterate in Python with **OpenAI Triton** (`@triton.jit`), drop down to **Composable Kernel (CK)** for templated HIP GEMM/conv fusion, and consume **AITER** (*AI Tensor Engine for ROCm*) for fused attention and MoE operators:

```bash {"name":"hip-triton-kernel","tag":"hip","excludeFromRunAll":"true","interactive":"false"}
podman run --rm -i --device amd.com/gpu=all --group-add keep-groups --ipc=host \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  bash -euo pipefail -c 'cat > /tmp/triton_add.py && python3 /tmp/triton_add.py' <<'EOF'
import torch, triton, triton.language as tl

@triton.jit
def add_kernel(x_ptr, y_ptr, out_ptr, n_elements, BLOCK: tl.constexpr):
    pid = tl.program_id(0)
    offs = pid * BLOCK + tl.arange(0, BLOCK)
    mask = offs < n_elements
    tl.store(out_ptr + offs, tl.load(x_ptr + offs, mask=mask) + tl.load(y_ptr + offs, mask=mask), mask=mask)

n = 1 << 20
x = torch.rand(n, device="cuda", dtype=torch.float16)
y = torch.rand(n, device="cuda", dtype=torch.float16)
out = torch.empty_like(x)
add_kernel[(triton.cdiv(n, 1024),)](x, y, out, n, BLOCK=1024)
print(f"Triton {triton.__version__} (ROCm) vector add OK (max_err={(out - (x + y)).abs().max().item()})")
EOF
```

> **Tip**
>
> **RDNA 4 (`gfx1200` / `gfx1201`) kernel-author note:** Community microbenchmarks on RDNA 4 have documented L0/L2 cache aliasing on exact power-of-two leading dimensions/K-strides (`2048`, `4096`, `8192`). When authoring custom Triton or HIP GEMM/attention kernels, benchmark padded or swizzled strides and check `rocprof-compute` cache-hit counters before assuming a kernel is compute-bound.

## Debugging (`rocgdb`) & Next-Gen Profiling (`rocprofv3`, `rocprof-compute`, `rocprof-systems`)

| Tool | Purpose | Required Podman Cap |
| --- | --- | --- |
| **`rocgdb`** | Source-level CPU + GPU HIP debugger | `--cap-add=SYS_PTRACE` |
| **`rocprofv3`** | Default CLI tracer & hardware counter collector (`ROCprofiler-SDK`) | `--cap-add=PERFMON` |
| **`rocprof-compute`** | Kernel-level Roofline, CU, LDS, and memory bottleneck analyzer (formerly Omniperf) | `--cap-add=PERFMON` |
| **`rocprof-systems`** | Full-system CPU + GPU + HIP/HSA/RCCL/OS timeline (formerly Omnitrace) | `--cap-add=PERFMON` |

```bash {"name":"hip-rocgdb-shell","tag":"hip","excludeFromRunAll":"true","interactive":"true"}
podman run --rm -it \
  --device amd.com/gpu=all --group-add keep-groups \
  --cap-add=SYS_PTRACE \
  -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full bash
# Inside container:
# hipcc -ggdb -O0 my_kernel.hip -o my_kernel && rocgdb ./my_kernel
```

```bash {"name":"hip-rocprofv3-example","tag":"hip","excludeFromRunAll":"true","interactive":"false"}
podman run --rm \
  --device amd.com/gpu=all --group-add keep-groups \
  --cap-add=PERFMON \
  -v "$PWD":/workspace -w /workspace \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full \
  bash -c "command -v rocprofv3 && rocprofv3 --version"
# Trace a binary:
# rocprofv3 --hip-trace --kernel-trace --output-format csv -- ./my_app
```

## Further Reading

- [HIP Documentation](https://rocm.docs.amd.com/projects/HIP/en/latest/)
- [ROCprofiler-SDK (`rocprofv3`)](https://rocm.docs.amd.com/projects/rocprofiler-sdk/en/latest/)
- [ROCm Compute Profiler (`rocprof-compute`)](https://rocm.docs.amd.com/projects/rocprofiler-compute/en/latest/)
- [ROCgdb Documentation](https://rocm.docs.amd.com/projects/ROCgdb/en/latest/)
