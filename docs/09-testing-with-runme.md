---
title: Testing with Runme
section: Operations & Reference
description: "Run and validate AMD ROCm documentation cells from Markdown using Runme."
order: 34
runme:
  version: v3
skipPrompts: true
---

# Testing with Runme

Runbooks are installed at `/usr/share/doc/amd-rocm/runbooks/` and executed with [**Runme**](https://docs.runme.dev/) (`runme` is preinstalled via `amd-rocm.Brewfile`).

```bash {"name":"runme-version-check","tag":"sysext-smoke,runme","interactive":"false"}
runme --version
```

## Tags

| Tag | GPU? | Verifies |
| --- | --- | --- |
| `ci` | No | `skopeo inspect --raw` manifests on Docker Hub/GHCR/Quay, Podman Quadlet `--dryrun`, Brewfile checks |
| `sysext-smoke` | No | Installed CLIs (`rocminfo`, `rocm_agent_enumerator`, `amd-smi`, `amd-ctk`, `amdgpu_top`, `lact`, `clinfo`, `lshw`, `amd-rocm-status`, `llmman`, `runme`) |
| `gpu-smoke` | Yes | Fast (<60s) AMD GPU execution checks |
| *(per-workload)* | Depends | `llmman`, `vllm`, `pytorch`, `migraphx`, `multimodal`, `rocm-ds`, `hip`, `domain-sdks`, `amdsmi`, `agents-rag` |

Long-running servers, interactive shells, and large downloads set `excludeFromRunAll="true"`.

## Commands

```bash {"name":"runme-list-installed","tag":"runme","excludeFromRunAll":"true","interactive":"false"}
(cd /usr/share/doc/amd-rocm/runbooks && runme list)
```

```bash {"name":"runme-run-single","tag":"runme","excludeFromRunAll":"true","interactive":"false"}
(cd /usr/share/doc/amd-rocm/runbooks && runme run overview-status)
```

```bash {"name":"runme-run-gpu-smoke","tag":"runme","excludeFromRunAll":"true","interactive":"false"}
(cd /usr/share/doc/amd-rocm/runbooks && runme run --all --tag=gpu-smoke --skip-prompts)
```

```bash {"name":"runme-just-helpers","tag":"runme","excludeFromRunAll":"true","interactive":"false"}
just docs-validate
just test-docs-ci
just test-workloads
just test-workloads pytorch
```
