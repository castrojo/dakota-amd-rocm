---
title: "AMD SMI, Observability & LACT"
section: Hero Workloads
description: "Monitor AMD GPU health, power, clocks, and thermals with amd-rocm-status, amd-smi, amdgpu_top, LACT, the Prometheus device-metrics-exporter Quadlet, and Instinct partitioning."
order: 19
runme:
  version: v3
skipPrompts: true
---

# AMD SMI, Observability & LACT

Monitor AMD GPU utilization, VRAM/GTT usage, thermals, power draw, RAS errors, and clocks continuously using **`amd-rocm-status`**, **`amd-smi`**, **`amdgpu_top`**, **`lactd`**, and the shipped **`amd-device-metrics-exporter.container`** Quadlet.

## Verify Exporter Manifest & Quadlet Syntax (CI)

```bash {"name":"amdsmi-ci-check","tag":"ci,amdsmi","interactive":"false"}
skopeo inspect --raw docker://docker.io/rocm/device-metrics-exporter:v1.5.4 >/dev/null
echo "OK: docker.io/rocm/device-metrics-exporter:v1.5.4"

if [ -x /usr/libexec/podman/quadlet ]; then
  qsrc=""
  for candidate in \
    "${REPO_ROOT:-}/files/amd-rocm/amd-device-metrics-exporter.container" \
    "files/amd-rocm/amd-device-metrics-exporter.container" \
    "../files/amd-rocm/amd-device-metrics-exporter.container" \
    "../../files/amd-rocm/amd-device-metrics-exporter.container" \
    "/usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container"; do
    if [ -n "$candidate" ] && [ -f "$candidate" ]; then
      qsrc="$candidate"
      break
    fi
  done
  test -n "$qsrc" || { echo "ERROR: amd-device-metrics-exporter.container not found" >&2; exit 1; }
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  cp "$qsrc" "$tmp/amd-device-metrics-exporter.container"
  XDG_CONFIG_HOME="$tmp" QUADLET_UNIT_DIRS="$tmp" /usr/libexec/podman/quadlet --user --dryrun >/dev/null
  echo "amd-device-metrics-exporter.container Quadlet dry-run OK ($qsrc)"
fi
```

## Verify Telemetry & Control Tools

```bash {"name":"amdsmi-sysext-smoke","tag":"sysext-smoke,amdsmi","interactive":"false"}
for cmd in amd-rocm-status amd-smi amdgpu_top lact rocminfo; do
  command -v "$cmd" >/dev/null || { echo "MISSING: $cmd" >&2; exit 1; }
done
amdgpu_top --version
lact --help | head -n 5
```

## Single-GPU Smoke Test (`amd-rocm-status` & `amd-smi`)

```bash {"name":"amdsmi-gpu-smoke","tag":"gpu-smoke,amdsmi","interactive":"false"}
amd-rocm-status
amd-smi metric -g 0 || amd-smi list
```

## Live Interactive Monitoring (`amd-smi monitor` & `amdgpu_top`)

```bash {"name":"amdsmi-live-monitor","tag":"amdsmi","excludeFromRunAll":"true","interactive":"true"}
amd-smi monitor
```

`amdgpu_top` provides a rich real-time TUI (and `--smi` / `--json` modes) showing GFX/MEM/VCN activity, VRAM vs GTT usage, PCIe link speed, and power draw:

```bash {"name":"amdsmi-amdgpu-top","tag":"amdsmi","excludeFromRunAll":"true","interactive":"true"}
amdgpu_top
```

## Power Limits, Fan Curves & OverDrive (`lactd` + LACT GUI)

`just install` enables `lactd.service` automatically. For graphical power capping, custom fan curves, and thermal monitoring on Radeon desktop GPUs, install the companion LACT Flatpak:

```bash {"name":"amdsmi-install-lact-gui","tag":"amdsmi","excludeFromRunAll":"true","interactive":"false"}
flatpak install -y flathub io.github.ilya_zlobintsev.LACT
```

## Deploy Prometheus `amd-device-metrics-exporter` as a User Quadlet

```bash {"name":"amdsmi-install-exporter","tag":"amdsmi","excludeFromRunAll":"true","interactive":"false"}
mkdir -p ~/.config/containers/systemd
cp /usr/share/amd-rocm/quadlets/amd-device-metrics-exporter.container ~/.config/containers/systemd/
systemctl --user daemon-reload
systemctl --user enable --now amd-device-metrics-exporter.service
curl -sS http://127.0.0.1:5000/metrics | head -n 20
```

> **Note**
>
> Some low-level hardware performance counters (`gpu_prof_*`) require `CAP_PERFMON` (`--cap-add=PERFMON`). Standard utilization, temperature, VRAM, and power metrics work directly with `/dev/kfd`, `/dev/dri`, and read-only `/sys`. The shipped Quadlet pins `:v1.5.4` for stability, so `AutoUpdate=registry` tracks digest updates on that tag until you bump the tag version.

## Instinct Compute & Memory Partitioning (`amd-smi partition`)

> **Note**
>
> **Hardware requirement:** Compute partitioning (`SPX`, `DPX`, `QPX`, `CPX`) and memory partitioning (`NPS1`, `NPS4`) apply to **AMD Instinct MI300 / MI350** datacenter accelerators. Consumer Radeon and Strix Halo GPUs do not support hardware partitioning.

```bash {"name":"amdsmi-partition-check","tag":"amdsmi","excludeFromRunAll":"true","interactive":"false"}
amd-smi partition --help | head -n 25
```

## Further Reading

- [AMD SMI Documentation](https://rocm.docs.amd.com/projects/amdsmi/en/latest/)
- [AMD Device Metrics Exporter](https://github.com/ROCm/device-metrics-exporter)
- [amdgpu_top Repository](https://github.com/Umio-Yasuno/amdgpu_top)
- [LACT Repository](https://github.com/ilya-zlobintsev/LACT)
