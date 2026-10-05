#!/usr/bin/env bash
# Re-export Qwen3-8B to OpenVINO INT4 with YaRN rope scaling for a 65,536-token context (Qwen3-8B serves 40,960 natively).
# Same compression as Intel's OpenVINO/Qwen3-8B-int4-ov (INT4_ASYM, group 128, ratio 1.0, scale estimation on wikitext2),
# so the only intended difference is the context extension. Qwen documents YaRN for Qwen3; factor 2 = 2 x 32,768.
# Needs ~29 GB peak RAM (swap helps); stop the OVMS service first to free its ~5.5 GB.
# Usage: MODELS_ROOT=/path/to/models scripts/export_qwen3_yarn.sh   (default ~/models; uses hf/ and ov/ under it)
set -euo pipefail
cd "$(dirname "$0")/.."
MODELS_ROOT=${MODELS_ROOT:-$HOME/models}
# /tmp is often a RAM-backed tmpfs: the exporter writes a full-precision intermediate copy (~16 GB) there and overflows it
export TMPDIR=$MODELS_ROOT/tmp; mkdir -p "$TMPDIR"
SRC=$MODELS_ROOT/hf/Qwen3-8B
OUT=$MODELS_ROOT/ov/Qwen3-8B-int4-yarn64k
if [ ! -f "$SRC/config.json" ]; then                     # original weights (16.4 GB, ungated)
  .venv-ov/bin/python -c "from huggingface_hub import snapshot_download; snapshot_download('Qwen/Qwen3-8B', local_dir='$SRC')"
fi
python3 - "$SRC/config.json" <<'PY'
import json, sys
p = sys.argv[1]; c = json.load(open(p))
c["rope_scaling"] = {"rope_type": "yarn", "factor": 2.0, "original_max_position_embeddings": 32768}
c["max_position_embeddings"] = 65536
json.dump(c, open(p, "w"), indent=2)
print("config:", c["rope_scaling"], "max_position_embeddings", c["max_position_embeddings"])
PY
/usr/bin/time -v .venv-ov/bin/optimum-cli export openvino -m "$SRC" --task text-generation-with-past \
  --weight-format int4 --group-size 128 --ratio 1.0 --scale-estimation --dataset wikitext2 "$OUT" 2>&1 \
  | grep -vE '━'                                       # keep everything except progress bars
# carry over Intel's chat template (tool-call format) unchanged
cp "$MODELS_ROOT/ov/Qwen3-8B-int4-ov/chat_template.jinja" "$OUT/" 2>/dev/null || true
rm -rf "$TMPDIR"
echo "EXPORT_DONE $OUT"
