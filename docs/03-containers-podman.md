---
title: Containers & Podman
section: Overview & Platform
description: "Rootless AMD GPU containers with Podman and CDI, --group-add keep-groups, persistent caches, offline transfers, and Quadlets."
order: 3
runme:
  version: v3
skipPrompts: true
---

# Containers & Podman

Project Bluefin runs GPU containers with rootless **Podman** and the **Container Device Interface (CDI)**. `amd-ctk-cdi.service` generates `/run/cdi/amd.json` automatically on boot whenever `/dev/kfd` is present.

## Verify & Refresh CDI

```bash {"name":"podman-cdi-check","tag":"sysext-smoke,podman","interactive":"false"}
amd-ctk cdi list
```

Regenerate `/run/cdi/amd.json` manually (for example after hotplugging an eGPU or updating the sysext):

```bash {"name":"podman-cdi-refresh","tag":"podman","excludeFromRunAll":"true","interactive":"false"}
sudo systemctl start amd-ctk-cdi.service
amd-ctk cdi list
```

## Why `--group-add keep-groups` Matters

The host udev rule `71-amd-rocm-kfd.rules` keeps `/dev/kfd` at mode `0666`, group `render`, and `TAG+="uaccess"` (matching systemd's `50-udev-default.rules` so both `amd-smi`'s `stat()`-based check and desktop users work out of the box). For host setups that restrict `/dev/kfd` or `/dev/dri` to `0660` (e.g. `render`/`video` groups), rootless Podman user-namespace mapping drops supplementary host groups unless you pass **`--group-add keep-groups`**.

Always include both flags when running AMD GPU containers rootlessly:

```bash {"name":"podman-gpu-smoke","tag":"gpu-smoke,podman","interactive":"false"}
podman run --rm \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full rocminfo | grep -E 'Marketing Name:|Name:\s+gfx' | head -n 10
```

> **Tip**
>
> Check that your account is in `render` and `video` if `/dev/kfd` returns `Permission denied` in headless SSH sessions (where systemd-logind `uaccess` ACLs are not applied):
> `groups` — and if missing, add your user to `render` and `video`, then start a new login session.

## GPU Selectors & Essential Container Flags

| Use Case | Podman Flag(s) |
| --- | --- |
| All AMD GPUs | `--device amd.com/gpu=all --group-add keep-groups` |
| Single GPU by index | `--device amd.com/gpu=0 --group-add keep-groups` |
| Shared memory for PyTorch / vLLM / SGLang | `--ipc=host` |
| DMA weight pinning for LLMs & NCCL/RCCL | `--ulimit memlock=-1 --ulimit stack=67108864` |
| GPU debugging (`rocgdb`) | `--cap-add=SYS_PTRACE` |
| Hardware counter profiling (`rocprofv3` / `rocprof-compute`) | `--cap-add=PERFMON` |
| Persistent MIOpen / Triton caches | `-v "$HOME/.cache/miopen/db:/root/.config/miopen" -v "$HOME/.cache/miopen/cache:/root/.cache/miopen" -v "$HOME/.cache/triton:/root/.triton"` |

> **Warning**
>
> **Avoid cold-start kernel recompiles:** ROCm MIOpen stores its tuning database (`.ukdb`/`.kdb`) under `MIOPEN_USER_DB_PATH` (`/root/.config/miopen`) and its **compiled binary kernel cache** under `MIOPEN_CUSTOM_CACHE_DIR` (`/root/.cache/miopen`). Without persisting **both** directories alongside `~/.cache/triton`, containers recompile kernels from scratch on every restart — stalling the first forward pass for tens of minutes. Create `~/.cache/miopen/{db,cache}`, `~/.cache/triton`, and `~/.cache/huggingface` once and mount them into every ML container.

> **Info**
>
> **Container ROCm version independence:** Self-contained ROCm userspace containers — including Ubuntu 26.04 builds (`rocm/dev-ubuntu-26.04:7.14.1-full`, `:10.2.0-full`, `rocm/pytorch:rocm7.14.1_ubuntu26.04_*`, `rocm/jax:rocm10.2.0_ubuntu26.04_*`) and architecture-specific `rocm/vllm` images (`rocm7.13.0_*`) — carry their own complete userspace stack over the host `amdgpu` kernel driver and do not need to match the host `amd-rocm` sysext's `7.2.4` runtime patch version.

## Verify Official ROCm Registry Images (CI)

```bash {"name":"podman-verify-rocm-images","tag":"ci,podman","interactive":"false"}
for img in \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full \
  docker.io/rocm/dev-ubuntu-26.04:latest \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

Check Docker Hub registry reachability (`401` or `200` confirms TLS connectivity):

```bash {"name":"podman-registry-reachability","tag":"ci,podman","interactive":"false"}
code="$(curl -sS -o /dev/null -w '%{http_code}' https://registry-1.docker.io/v2/)"
echo "registry-1.docker.io status: ${code}"
test "$code" = "401" -o "$code" = "200"
```

## Interactive ROCm PyTorch Shell with Persistent Caches

```bash {"name":"podman-pytorch-shell","tag":"podman","excludeFromRunAll":"true","interactive":"true"}
mkdir -p "$HOME/.cache/huggingface" "$HOME/.cache/miopen/db" "$HOME/.cache/miopen/cache" "$HOME/.cache/triton"
podman run --rm -it \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host \
  --ulimit memlock=-1 --ulimit stack=67108864 \
  -v "$PWD":/workspace -w /workspace \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  -v "$HOME/.cache/miopen/db":/root/.config/miopen \
  -v "$HOME/.cache/miopen/cache":/root/.cache/miopen \
  -v "$HOME/.cache/triton":/root/.triton \
  docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 bash
```

## Offline Image Transfer

```bash {"name":"podman-offline-archive","tag":"podman","excludeFromRunAll":"true","interactive":"false"}
skopeo copy \
  docker://docker.io/rocm/pytorch:rocm7.14.1_ubuntu26.04_py3.14_pytorch_release_2.12.0 \
  docker-archive:rocm-pytorch-7.14.1-ubuntu26.04.tar
podman load -i rocm-pytorch-7.14.1-ubuntu26.04.tar
podman images
```

## Podman Quadlets

Install the shipped Prometheus AMD Device Metrics Exporter template:

```bash {"name":"podman-install-exporter-quadlet","tag":"podman","excludeFromRunAll":"true","interactive":"false"}
mkdir -p ~/.config/containers/systemd
cp /usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container ~/.config/containers/systemd/
systemctl --user daemon-reload
systemctl --user enable --now amd-device-metrics-exporter.service
systemctl --user status amd-device-metrics-exporter.service
```

To keep user Quadlets running after logout: `sudo loginctl enable-linger "$USER"`.

## Further Reading

- [Workload Catalog](workloads/00-workload-catalog.md)
- [AMD Container Toolkit CDI Guide](https://rocm.docs.amd.com/projects/container-toolkit/en/latest/)
- [Podman Quadlet (`podman-systemd.unit(5)`)](https://docs.podman.io/en/latest/markdown/podman-systemd.unit.5.html)
