#!/usr/bin/env bash
# Single-user LLM server: Gemma 4 26B-A4B (mixture of experts, ~4B parameters active per token) on the Arc iGPU via
# OpenVINO Model Server (Docker), with prefix caching and tool-call + reasoning parsers. OpenAI API at :8000/v3.
# Run in the foreground (systemd unit: ovms-llm.service). Override the model with the variables below.
set -euo pipefail
MODELS=${MODELS_DIR:-$HOME/models/ov}
MODEL_NAME=${MODEL_NAME:-gemma-4-26b-a4b}
MODEL_DIR=${MODEL_DIR:-gemma-4-26b-a4b-it-int4-ov}
TOOL_PARSER=${TOOL_PARSER:-gemma4}
REASONING_PARSER=${REASONING_PARSER:-gemma4}
docker rm -f ovms-llm >/dev/null 2>&1 || true
exec docker run --name ovms-llm --rm \
  --device /dev/dri --group-add "$(stat -c %g /dev/dri/renderD128)" \
  -p 127.0.0.1:8000:8000 -v "$MODELS":/models:ro \
  openvino/model_server:latest-gpu \
  --rest_port 8000 --model_name "$MODEL_NAME" --model_path "/models/$MODEL_DIR" --task text_generation \
  --target_device GPU --enable_prefix_caching true --cache_size 4 \
  --tool_parser "$TOOL_PARSER" --reasoning_parser "$REASONING_PARSER"
