# Single-user LLM server on an Intel NUC

A private, always-on, OpenAI-compatible LLM endpoint for one person, built for an Intel Core Ultra 7 258V NUC
(Lunar Lake: Arc 140V iGPU, 32 GB shared LPDDR5X). Install it with one command and point any OpenAI-compatible client
or agent at it.

**What runs:** Qwen3-8B (INT4, context extended to 65,536 tokens with YaRN) on the Arc iGPU, served by OpenVINO Model
Server (OVMS) in Docker, with speculative decoding (Qwen3-0.6B draft), prefix caching, tool-call and reasoning parsing,
and an optional prefix-cache warm-up.

## Install
Requirements: Ubuntu with the Intel GPU driver, sudo, ~10 GB disk for the models. The one-time 64k export also needs
~32 GB of temporary disk and ~29 GB of RAM including swap (it downloads the original 16.4 GB weights).
```bash
git clone https://github.com/AshwinSri23/nuc-llm-server && cd nuc-llm-server
make install                    # Ansible in a local venv -> Docker, models, 64k export, systemd services
curl http://127.0.0.1:8000/v3/models
```
`make install` is idempotent (rerun it to update). `make uninstall` removes the services and keeps the models.

## Use
- Base URL `http://127.0.0.1:8000/v3`, model `qwen3-8b`, any API key.
- Turn thinking off for fast replies (a simple question goes from ~22 s to ~0.2 s): send
  `"chat_template_kwargs": {"enable_thinking": false}` in the request body (most clients have an "extra body" setting).
- Cap `max_tokens` (e.g. 4096): prompt + `max_tokens` must fit in 65,536.
- To reach it from other devices, expose it only on a private network (e.g. Tailscale), never the internet.

**Optional warm-up:** save a request prefix your client always sends (its system prompt and tool schemas) as
`/etc/ovms-warm/<name>.json` (`{"messages": [...], "tools": [...]}`). It is pre-loaded into the cache at service start
and again daily, with any `Conversation started: <date>` line patched to today, so the first request isn't cold.

## Performance (measured on this machine)
| | |
|---|---|
| Decode speed | 22.8 tok/s, ~37 tok/s with speculative decoding on short chat (vs 8.9 on llama.cpp Vulkan) |
| Context | 65,536 tokens (recall correct at 61k; perplexity 14.29 vs 14.39 for the original) |
| First agent turn, warmed vs cold (~6k-token prompt) | 0.13-0.6 s vs 9.5 s |
| Memory | ~5.5 GB of 31 GB |

Speculative decoding helps chat most; agent turns are dominated by reading long prompts, so they gain ~2%.
Splitting the model across the iGPU and NPU was measured slower (shared memory bandwidth, iGPU power throttling), so
everything runs on the iGPU.

## Layout
| path | what |
|---|---|
| `scripts/ovms_up.sh` | starts OVMS (model, draft, caching, parsers) |
| `scripts/ovms_warm.py` | prefix-cache warm-up |
| `scripts/export_qwen3_yarn.sh` | re-exports Qwen3-8B with a 64k YaRN context (OpenVINO INT4) |
| `scripts/install.sh`, `ansible/` | the installer: roles `common` (Docker, directories) and `inference` (models, services) |

## Limits
Single node, single user. An 8B model is good for everyday tasks but weaker than frontier models on hard multi-step
work. Cold reading of very long prompts is slow (7.7 min at 61k tokens); the prefix cache avoids re-reading within a
conversation.
