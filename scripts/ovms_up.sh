#!/usr/bin/env bash
# Single-user LLM server: Qwen3-8B on the Arc iGPU via OpenVINO Model Server (Docker), speculative decoding with a
# Qwen3-0.6B draft on the iGPU, prefix caching, Qwen3 tool-call + reasoning parsers. OpenAI API at :8000/v3.
# Run in the foreground (systemd unit: ovms-qwen3.service).
set -euo pipefail
MODELS=${MODELS_DIR:-$HOME/models/ov}
docker rm -f ovms-qwen3 >/dev/null 2>&1 || true
# --tool_parser hermes3 is OVMS's name for the <tool_call> JSON format Qwen3 emits
exec docker run --name ovms-qwen3 --rm \
  --device /dev/dri --group-add "$(stat -c %g /dev/dri/renderD128)" \
  -p 127.0.0.1:8000:8000 -v "$MODELS":/models:ro \
  openvino/model_server:latest-gpu \
  --rest_port 8000 --model_name qwen3-8b --model_path /models/Qwen3-8B-int4-yarn64k --task text_generation \
  --target_device GPU --enable_prefix_caching true --cache_size 4 \
  --tool_parser hermes3 --reasoning_parser qwen3 \
  --draft_model_path /models/Qwen3-0.6B-int4-ov --draft_device GPU
