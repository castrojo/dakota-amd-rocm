---
title: Local AI & Coding Agents (llmman)
section: Hero Workloads
description: "Run local LLMs, coding agents, llama.cpp ROCm server, OpenAI- and Anthropic-compatible APIs, and Open WebUI on Project Bluefin using preinstalled llmman and rootless Podman."
order: 11
runme:
  version: v3
skipPrompts: true
---

# Local AI & Coding Agents (`llmman` & `llama.cpp` ROCm)

**`llmman`** is preinstalled via `/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile` and exposes OpenAI- and Anthropic-compatible APIs on port **`17434`**. For direct GGUF serving with AMD's HIP backend (or Vulkan fallback on bleeding-edge silicon), pair it with the official **`llama.cpp` ROCm** container.

## Verify Container Manifests, Brewfile & Quadlet Syntax (CI)

```bash {"name":"llmman-ci-check","tag":"ci,llmman","interactive":"false"}
bf=""
for candidate in \
  "${REPO_ROOT:-}/files/amd-rocm/amd-rocm.Brewfile" \
  "files/amd-rocm/amd-rocm.Brewfile" \
  "../files/amd-rocm/amd-rocm.Brewfile" \
  "../../files/amd-rocm/amd-rocm.Brewfile" \
  "/usr/share/ublue-os/homebrew/preinstall.d/amd-rocm.Brewfile"; do
  if [ -n "$candidate" ] && [ -f "$candidate" ]; then
    bf="$candidate"
    break
  fi
done
test -n "$bf" || { echo "ERROR: amd-rocm.Brewfile not found" >&2; exit 1; }
grep -q 'llmman' "$bf"
grep -q 'runme' "$bf"
for img in \
  ghcr.io/ggml-org/llama.cpp:server-rocm \
  ghcr.io/open-webui/open-webui:main; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
echo "Verified Brewfile ($bf)"
```

Validate the Open WebUI and `llama.cpp` ROCm Quadlet units:

```bash {"name":"llmman-quadlet-dryrun","tag":"ci,llmman","interactive":"false"}
if [ ! -x /usr/libexec/podman/quadlet ]; then
  echo "quadlet binary not present; skipping dryrun"
  exit 0
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/llama-cpp-rocm.container" <<'EOF'
[Unit]
Description=llama.cpp ROCm OpenAI-Compatible Server
After=network-online.target

[Container]
Image=ghcr.io/ggml-org/llama.cpp:server-rocm
AddDevice=amd.com/gpu=all
GroupAdd=keep-groups
PodmanArgs=--ipc=host --ulimit memlock=-1
PublishPort=127.0.0.1:8080:8080
Volume=%h/.cache/huggingface:/root/.cache/huggingface
Exec=--hf-repo unsloth/Qwen3-8B-GGUF:Q4_K_M --host 0.0.0.0 --port 8080 -ngl 99 -c 32768 --flash-attn on

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
cat > "$tmp/open-webui.container" <<'EOF'
[Unit]
Description=Open WebUI for Local LLMs
After=network-online.target

[Container]
Image=ghcr.io/open-webui/open-webui:main
PublishPort=127.0.0.1:3000:8080
Environment=OPENAI_API_BASE_URL=http://host.containers.internal:17434/v1
Environment=WEBUI_AUTH=false
Volume=open-webui:/app/backend/data

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
XDG_CONFIG_HOME="$tmp" QUADLET_UNIT_DIRS="$tmp" /usr/libexec/podman/quadlet --user --dryrun >/dev/null
echo "llama.cpp ROCm + Open WebUI Quadlet dry-run OK"
```

## Verify `llmman` Installation

```bash {"name":"llmman-sysext-smoke","tag":"sysext-smoke,llmman","interactive":"false"}
if ! command -v llmman >/dev/null 2>&1; then
  echo "llmman not installed yet — run: brew install llmmanorg/tap/llmman" >&2
  exit 1
fi
llmman --version
```

## Single-GPU Runtime Check

```bash {"name":"llmman-gpu-smoke","tag":"gpu-smoke,llmman","interactive":"false"}
rocm_agent_enumerator
amd-smi list
podman run --rm --device amd.com/gpu=all --group-add keep-groups \
  ghcr.io/ggml-org/llama.cpp:server-rocm --version
```

## Discover, Pull & Run Local Models with `llmman`

```bash {"name":"llmman-pull-run","tag":"llmman","excludeFromRunAll":"true","interactive":"true"}
llmman search qwen3
llmman pull qwen3.8
llmman run qwen3.8
```

## Launch Local Coding Agents (`llmman launch`)

`llmman launch` starts a local inference backend, loads your model, and launches coding agent CLIs wired straight to your AMD GPU with no cloud API key:

```bash {"name":"llmman-launch-agent","tag":"llmman","excludeFromRunAll":"true","interactive":"true"}
llmman launch claude --model qwen3.8
# Other supported agents:
# llmman launch opencode --model qwen3.8
# llmman launch codex --model qwen3.8
# llmman launch hermes --model qwen3.8
# llmman launch openclaw --model qwen3.8
```

## Serve `llama.cpp` with ROCm (`gfx1100`, `gfx1201`, Strix Halo `gfx1151`)

Community testing shows **`llama.cpp` GGML HIP kernels** bypass `rocWMMA` dependencies for reliable execution across **RDNA 3**, **RDNA 4**, and **Strix Halo (`gfx1151`)**:

```bash {"name":"llamacpp-rocm-serve","tag":"llmman","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/.cache/huggingface"
podman run --rm \
  --device amd.com/gpu=all \
  --group-add keep-groups \
  --ipc=host --ulimit memlock=-1 \
  -p 127.0.0.1:8080:8080 \
  -v "$HOME/.cache/huggingface":/root/.cache/huggingface \
  ghcr.io/ggml-org/llama.cpp:server-rocm \
  --hf-repo unsloth/Qwen3-8B-GGUF:Q4_K_M \
  --host 0.0.0.0 --port 8080 \
  -ngl 99 -c 32768 --flash-attn on
```

> **Tip**
>
> **Strix Halo (`gfx1151`) & long-context tip:** On unified-memory systems (64–128 GB), add `-fa on` (`--flash-attn on`) and use `-ctk q8_0 -ctv q8_0` to keep long-context KV caches compact without hurting accuracy. If a brand-new APU hits an upstream HIP regression on a specific kernel, **Vulkan** (RADV on Project Bluefin) provides a rock-solid crash-free fallback backend in `llama.cpp`.

## Serve `llmman` API & Point Coding Agents

```bash {"name":"llmman-serve-api","tag":"llmman","excludeFromRunAll":"true","interactive":"false"}
llmman serve --host 127.0.0.1 --port 17434
```

```bash {"name":"llmman-coding-agent-env","tag":"llmman","excludeFromRunAll":"true","interactive":"false"}
export OPENAI_BASE_URL="http://127.0.0.1:17434/v1"
export OPENAI_API_KEY="local"
curl -sS "${OPENAI_BASE_URL}/models"
```

## Deploy Open WebUI as a Podman Quadlet

```bash {"name":"llmman-install-open-webui","tag":"llmman","excludeFromRunAll":"true","interactive":"false"}
mkdir -p ~/.config/containers/systemd
cat > ~/.config/containers/systemd/open-webui.container <<'EOF'
[Unit]
Description=Open WebUI for Local LLMs
After=network-online.target

[Container]
Image=ghcr.io/open-webui/open-webui:main
PublishPort=127.0.0.1:3000:8080
Environment=OPENAI_API_BASE_URL=http://host.containers.internal:17434/v1
Environment=WEBUI_AUTH=false
Volume=open-webui:/app/backend/data

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now open-webui.service
echo "Open WebUI available at http://127.0.0.1:3000"
```

## Further Reading

- [llmman Project Repository](https://github.com/llmmanorg/llmman)
- [llama.cpp HIP/ROCm Build Guide](https://github.com/ggml-org/llama.cpp/blob/master/docs/build.md#hip)
- [Open WebUI Documentation](https://docs.openwebui.com/)
- [Autonomous Agents & Private RAG](10-autonomous-agents-rag.md)
