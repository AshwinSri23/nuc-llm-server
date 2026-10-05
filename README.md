# Single-user LLM server on an Intel NUC

A private, always-on, OpenAI-compatible LLM endpoint for one person, built for an Intel Core Ultra 7 258V NUC
(Lunar Lake: Arc 140V iGPU, 32 GB shared LPDDR5X). Install it with one command and point any OpenAI-compatible client
or agent at it.

**What runs:** Gemma 4 26B-A4B (a mixture-of-experts model: 26B parameters, ~4B used per token; INT4) on the Arc iGPU,
served by OpenVINO Model Server (OVMS) in Docker, with prefix caching, tool-call and reasoning parsing, and an
optional prefix-cache warm-up.

## Install
Requirements: Ubuntu with the Intel GPU driver, sudo, 32 GB RAM, ~16 GB disk for the model.
```bash
git clone https://github.com/AshwinSri23/nuc-llm-server && cd nuc-llm-server
make install                    # Ansible in a local venv -> Docker, model download, systemd services
curl http://127.0.0.1:8000/v3/models
```
`make install` is idempotent (rerun it to update). `make uninstall` removes the services and keeps the model.
To serve a different OpenVINO model, change `model_repo`, `model_name` and the parsers in
`ansible/inventory/group_vars/nucs/main.yml`.

## Use
- Base URL `http://127.0.0.1:8000/v3`, model `gemma-4-26b-a4b`, any API key.
- Thinking is off unless a request sends `"chat_template_kwargs": {"enable_thinking": true}`.
- Context: the model supports 256k tokens; 60k-token prompts are verified. Keep prompt + `max_tokens` within what
  your client is configured for (e.g. 65,536 with `max_tokens` 4096).
- To reach it from other devices, expose it only on a private network (e.g. Tailscale), never the internet.

**Optional warm-up:** save a request prefix your client always sends (its system prompt and tool schemas) as
`/etc/ovms-warm/<name>.json` (`{"messages": [...], "tools": [...]}`). It is pre-loaded into the cache at service start
and again daily, with any `Conversation started: <date>` line patched to today, so the first request isn't cold.
Saved prefixes go stale when the client's prompt changes; a gateway in front of the server can keep a folder
current from live traffic. Add that folder to `warmup_extra_dirs`.

## Why this model (measured on this machine)
Same server settings, same agent workload (a recorded 21-request agent session plus tool-selection and reasoning
checks), thinking off.

| | Gemma 4 26B-A4B (served) | Qwen3-8B (dense) | Qwen3.5-35B-A3B (MoE) |
|---|---|---|---|
| Decode | **29.9 tok/s** | 22.8 tok/s (31.8 with a draft model) | 18.8 tok/s |
| First token, warm agent turn | **0.28 s** | 0.34 s | 5.9 s (prefix cache not effective) |
| First token, cold ~6k-token prompt | 10.6 s | **8.3 s** | 19.0 s |
| 21-request agent session | 31.7 s | **28.8 s** | 122.6 s |
| Tool selection / reasoning checks | 13/14, 15/15 | 13/14, 14/15 | 14/14, 13/15 |
| Memory | ~20 GB | **~5.5 GB** | ~25 GB |

The MoE reads far fewer weight bytes per generated token than a dense 8B, so it writes faster on this
bandwidth-limited iGPU while being a much larger model. Decode is memory-bound here; prompt reading is compute-bound,
which is why cold prompts did not speed up. Qwen3.5's hybrid attention does not get prefix-cache reuse in this OVMS
release, which rules it out for agent use for now.

## Layout
| path | what |
|---|---|
| `scripts/ovms_up.sh` | starts OVMS (model, caching, parsers; overridable with environment variables) |
| `scripts/ovms_warm.py` | prefix-cache warm-up |
| `scripts/install.sh`, `ansible/` | the installer: roles `common` (Docker, directories) and `inference` (model, services) |

## Limits
Single node, single user. Uses ~20 GB of the 32 GB shared memory. Cold reading of very long prompts is slow (about
3 minutes at 60k tokens); the prefix cache avoids re-reading within a conversation.
