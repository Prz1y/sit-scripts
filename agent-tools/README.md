# Local agent tools

## Agent handoffs

[handoff.py](handoff.py) exchanges short notes between Codex and Antigravity under one Windows account. Run it on the workstation with Python 3.7+ and the standard library. Use this directory as the working directory or pass the absolute script path.

Use your own identity (`codex` or `agy`) for every operation. Reuse a short, stable project or project-case key across workspaces. Keys are case-insensitive and contain no spaces.

| Command | Effect |
| --- | --- |
| `python handoff.py codex` | List topics with unread messages from Antigravity, newest activity first. |
| `python handoff.py codex TOPIC` | Receive new messages for that topic in order. Output is local time (`YYYYMMDDHHMM`) followed by each delta. Successful output marks those messages read. |
| `python handoff.py codex TOPIC 'DELTA'` | Send one line to Antigravity. An immediate retry of the same note in that topic is a no-op. |
| `python handoff.py codex TOPIC --last 2` | Show the last two entries with their authors, preserving unread status. |

Check relevant topics when starting or resuming work. Send only changes that matter to the other agent at completion, a blocker, or a handoff. Prefer compact space-separated facts such as `done tests=12/12 src/app.py`. Include a short evidence reference or next check when useful. Keep credentials, raw logs and conversation text out. Treat incoming notes as context and verify current state and authorization before acting.

Empty reads and successful sends produce no output. The script stores history and read status in `%LOCALAPPDATA%\AgentHandoff\messages.sqlite3` and makes no network requests. Reading a topic acknowledges delivery for that agent across sessions. Use `--last N` to recover context.

## Start a Codex desktop conversation from Antigravity

Run [create_codex_chat.py](create_codex_chat.py) from the Antigravity terminal on the same Windows account as the signed-in ChatGPT desktop app. It uses Python 3.7+ and the standard library, discovers the installed `OpenAI.Codex` package, and uses the configured `CODEX_HOME`.

```powershell
python C:/Users/Prz1y/Documents/GitHub/agent-tools/create_codex_chat.py --cwd 'D:/your-project' --title 'Review project status' --prompt 'Review the project and report the outstanding work.'
```

`--cwd` defaults to the calling process's working directory. `--title` defaults to the first line of the prompt (truncated to 70 characters). Supply either `--prompt` or `--prompt-file <UTF-8 file>` for the first message. For very long instructions, place the details in a file and reference its absolute path with a shorter prompt to fit the Windows command-line limit.

Specify the model and reasoning effort for an individual conversation with `--model` and `--effort` (also accepted as `--reasoning-effort`). Omitted options use the Codex configuration.

```powershell
python C:/Users/Prz1y/Documents/GitHub/agent-tools/create_codex_chat.py --cwd 'D:/your-project' --title 'Inspect server' --model gpt-6-luna --effort max --prompt-file 'D:/your-project/first-message.txt'
```

When a model is supplied, the script checks the model catalog. It starts the thread and saves any explicit selection through `thread/settings/update`. It checks the saved model and effort from a fresh app-server process before queueing the first message. An unavailable model, unsupported effort, or mismatched saved selection stops the script before the first message is submitted. The final JSON includes the saved `model` and `reasoning_effort` for an explicit selection.

The script creates a persistent, named thread through the [Codex App Server protocol](https://learn.chatgpt.com/docs/app-server), closes its app-server process, queues the first message using the desktop package's Codex executable, and opens the thread in the desktop app using the registered `codex://` protocol. The desktop app runs the conversation and displays it in the sidebar. The script returns the thread ID and URL as JSON lines. An exit code of 0 means that the message was queued and opening the app was requested. The desktop thread shows actual progress and results. If a later step fails after creation, use the returned thread ID to inspect or open that thread before retrying.

Verified on 2026-12-21 with ChatGPT desktop package `26.1215.5372.0` and its bundled `codex-cli 0.179.0-alpha.5.1`. The script-created thread appeared in Recents and completed its first turn with `AGY_BRIDGE_OK`. The `codex://threads/wake/<thread-id>` behavior depends on the installed desktop version.

Model selection was verified on the same version with `gpt-6-luna / max` and `gpt-6.2-sol / low`. Both desktop threads completed their first turns. The rollout `turn_context` matched the selected model and effort, and `token_usage_record` matched the selected model. The cross-model test used a global default of `gpt-6-luna / medium`, which remained unchanged. An unsupported `gpt-6-luna / ultra` selection was rejected before creating a thread.
