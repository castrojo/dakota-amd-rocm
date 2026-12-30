---
title: Autonomous Agents & Private RAG
section: Hero Workloads
description: "Run sandboxed AI agents with OpenShell on rootless Podman alongside local Docling Serve document parsing and Qdrant vector RAG routed to llmman or vLLM ROCm."
order: 20
runme:
  version: v3
skipPrompts: true
---

# Autonomous Agents & Private RAG

Run autonomous coding and workflow agents inside default-deny [**OpenShell**](https://github.com/ai-openshell/openshell) sandboxes backed by rootless **Podman**, routed to your local AMD GPU inference endpoint (`llmman` port `17434` or `vLLM` / `llama.cpp` port `8000`/`8080`). Pair them with **Docling Serve** and **Qdrant** for completely private local Retrieval-Augmented Generation (RAG).

## Verify Container Manifests & Quadlet Syntax (CI)

```bash {"name":"agents-rag-ci-manifests","tag":"ci,agents-rag","interactive":"false"}
for img in \
  quay.io/docling-project/docling-serve-cpu:latest \
  docker.io/qdrant/qdrant:latest; do
  skopeo inspect --raw "docker://${img}" >/dev/null
  echo "OK: ${img}"
done
```

Validate both the Docling Serve and Qdrant Podman Quadlet units:

```bash {"name":"agents-rag-quadlet-dryrun","tag":"ci,agents-rag","interactive":"false"}
if [ ! -x /usr/libexec/podman/quadlet ]; then
  echo "quadlet binary not present; skipping dryrun"
  exit 0
fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/docling-serve.container" <<'EOF'
[Unit]
Description=Docling Serve Document Parsing API
After=network-online.target

[Container]
Image=quay.io/docling-project/docling-serve-cpu:latest
PublishPort=127.0.0.1:5001:5001
Environment=DOCLING_SERVE_ENABLE_UI=1

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
cat > "$tmp/qdrant.container" <<'EOF'
[Unit]
Description=Qdrant Local Vector Database
After=network-online.target

[Container]
Image=docker.io/qdrant/qdrant:latest
PublishPort=127.0.0.1:6333:6333
Volume=qdrant-storage:/qdrant/storage

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
XDG_CONFIG_HOME="$tmp" QUADLET_UNIT_DIRS="$tmp" /usr/libexec/podman/quadlet --user --dryrun >/dev/null
echo "Docling Serve + Qdrant Quadlet dry-run OK"
```

## Single-GPU Readiness Check

```bash {"name":"agents-rag-gpu-smoke","tag":"gpu-smoke,agents-rag","interactive":"false"}
podman run --rm --device amd.com/gpu=all --group-add keep-groups \
  docker.io/rocm/dev-ubuntu-26.04:7.14.1-full amd-smi list
systemctl --user status podman.socket --no-pager || true
```

## Sandboxed Agents with Standalone OpenShell

The **OpenShell** companion sysext (`castrojo/dakota-nvidia-dgx` `just install-openshell`) works independently of GPU vendor and pairs cleanly with `dakota-amd-rocm`. Route your agent CLI or sandboxed runtime directly to your local AMD inference server:

- **`llmman`:** `http://127.0.0.1:17434/v1` (see [Local AI & Coding Agents](01-local-ai-llmman.md))
- **`llama.cpp` ROCm:** `http://127.0.0.1:8080/v1`
- **`vLLM` ROCm:** `http://127.0.0.1:8000/v1` (see [LLM Serving](02-llm-serving-vllm-sglang.md))

```bash {"name":"agents-openshell-verify","tag":"agents-rag","excludeFromRunAll":"true","interactive":"false"}
systemctl --user status podman.socket openshell-gateway.service --no-pager || true
command -v openshell >/dev/null && openshell status || echo "OpenShell not installed (optional standalone companion sysext)."
```

## Private RAG: Docling Serve & Qdrant Quadlets

**Docling Serve** converts complex PDFs, scanned documents, and multi-column tables into clean Markdown/JSON (with a web UI at `/ui`), and **Qdrant** stores embeddings locally for fast retrieval. Running `docling-serve-cpu` keeps your AMD GPU VRAM 100% free for your LLM and embedding models (or run custom Docling OCR/embedding scripts inside `docker.io/rocm/pytorch` for GPU acceleration):

```bash {"name":"agents-rag-install-quadlets","tag":"agents-rag","excludeFromRunAll":"true","interactive":"false"}
mkdir -p "$HOME/.config/containers/systemd"
cat > "$HOME/.config/containers/systemd/docling-serve.container" <<'EOF'
[Unit]
Description=Docling Serve Document Parsing API
After=network-online.target

[Container]
Image=quay.io/docling-project/docling-serve-cpu:latest
PublishPort=127.0.0.1:5001:5001
Environment=DOCLING_SERVE_ENABLE_UI=1

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
cat > "$HOME/.config/containers/systemd/qdrant.container" <<'EOF'
[Unit]
Description=Qdrant Local Vector Database
After=network-online.target

[Container]
Image=docker.io/qdrant/qdrant:latest
PublishPort=127.0.0.1:6333:6333
Volume=qdrant-storage:/qdrant/storage

[Service]
Restart=on-failure

[Install]
WantedBy=default.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now docling-serve.service qdrant.service
echo "Docling UI: http://127.0.0.1:5001/ui | Qdrant Dashboard: http://127.0.0.1:6333/dashboard"
```

```bash {"name":"agents-rag-healthcheck","tag":"agents-rag","excludeFromRunAll":"true","interactive":"false"}
curl -fsS http://127.0.0.1:5001/health && echo ""
curl -fsS http://127.0.0.1:6333/healthz && echo ""
```

## Further Reading

- [OpenShell Repository](https://github.com/ai-openshell/openshell)
- [Docling Serve Documentation](https://github.com/docling-project/docling-serve)
- [Qdrant Documentation](https://qdrant.tech/documentation/)
