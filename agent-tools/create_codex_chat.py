"""Create and start a visible local Codex desktop conversation on Windows."""

import argparse
from contextlib import contextmanager
import json
import os
from pathlib import Path
import queue
import subprocess
import sys
import threading
import time
import uuid
import winreg


def desktop_executable():
    command = (
        "[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false); "
        "Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | "
        "Select-Object -First 1 -ExpandProperty InstallLocation"
    )
    result = subprocess.run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-Command", command],
        capture_output=True, encoding="utf-8", timeout=20,
        creationflags=subprocess.CREATE_NO_WINDOW,
    )
    if result.returncode or not result.stdout.strip():
        raise RuntimeError("Cannot locate the installed OpenAI.Codex desktop package.")
    executable = Path(result.stdout.strip()) / "app" / "resources" / "codex.exe"
    if not executable.is_file():
        raise RuntimeError(f"Desktop app-server executable is missing: {executable}")
    return executable


def codex_environment():
    env = {key: value for key, value in os.environ.items() if not key.upper().startswith("CODEX_")}
    home = os.environ.get("CODEX_HOME")
    if not home:
        try:
            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment") as key:
                home = winreg.QueryValueEx(key, "CODEX_HOME")[0]
        except FileNotFoundError:
            home = str(Path.home() / ".codex")
    env["CODEX_HOME"] = os.path.expandvars(home)
    return env


@contextmanager
def app_server(executable, env, cwd):
    process = subprocess.Popen(
        [str(executable), "app-server"], cwd=cwd, env=env,
        stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
        text=True, encoding="utf-8", creationflags=subprocess.CREATE_NO_WINDOW,
    )
    lines = queue.Queue()

    def read_stdout():
        try:
            for line in process.stdout:
                lines.put(line)
        finally:
            lines.put(None)

    threading.Thread(target=read_stdout, daemon=True).start()
    request_id = 0

    def send(message):
        process.stdin.write(json.dumps(message) + "\n")
        process.stdin.flush()

    def request(method, params):
        nonlocal request_id
        request_id += 1
        send({"id": request_id, "method": method, "params": params})
        deadline = time.monotonic() + 60
        while time.monotonic() < deadline:
            try:
                line = lines.get(timeout=max(0, deadline - time.monotonic()))
            except queue.Empty:
                break
            if line is None:
                raise RuntimeError(f"App server exited during {method} (exit: {process.poll()}).")
            message = json.loads(line)
            if "id" in message and "method" in message:
                raise RuntimeError(f"App server requires a response to {message['method']}.")
            if message.get("id") == request_id:
                if "error" in message:
                    raise RuntimeError(f"{method}: {message['error']}")
                return message["result"]
        raise RuntimeError(f"App server timed out during {method}.")

    try:
        request("initialize", {
            "clientInfo": {"name": "agy_codex_bridge", "title": "AGY Codex Bridge", "version": "1.1.0"},
            "capabilities": {"experimentalApi": True},
        })
        send({"method": "initialized", "params": {}})
        yield request
    finally:
        # Release the new thread before submitting the first message. The desktop
        # app must own the first turn so it can stream the conversation in its UI.
        try:
            process.stdin.close()
        except OSError:
            pass
        try:
            process.wait(timeout=12)
        except subprocess.TimeoutExpired:
            process.terminate()
            process.wait(timeout=8)
        finally:
            process.stdout.close()


def validate_model(request, model, effort):
    params = {"includeHidden": True, "limit": 80}
    while True:
        page = request("model/list", params)
        match = next((entry for entry in page["data"] if entry["model"] == model), None)
        if match is not None:
            efforts = [item["reasoningEffort"] for item in match["supportedReasoningEfforts"]]
            if effort is not None and effort not in efforts:
                raise RuntimeError(f"{model} does not support effort {effort}. Available: {', '.join(efforts)}")
            return
        if not page.get("nextCursor"):
            raise RuntimeError(f"Model is unavailable in the Codex catalog: {model}")
        params["cursor"] = page["nextCursor"]


def verify_selection(settings, model, effort):
    for field, requested in (("model", model), ("reasoningEffort", effort)):
        if requested is not None and settings.get(field) != requested:
            raise RuntimeError(f"Requested {field} {requested}, got {settings.get(field)}.")


def create_named_thread(executable, env, cwd, title, model=None, effort=None):
    with app_server(executable, env, cwd) as request:
        params = {"cwd": str(cwd), "ephemeral": False, "serviceName": "agy_codex_bridge"}
        if model is not None:
            validate_model(request, model, effort)
            params["model"] = model
        if effort is not None:
            params["config"] = {"model_reasoning_effort": effort}
        result = request("thread/start", params)
        thread_id = str(uuid.UUID(result["thread"]["id"]))
        try:
            request("thread/name/set", {"threadId": thread_id, "name": title})
            if model is not None or effort is not None:
                verify_selection(result, model, effort)
                # Startup settings are local to this App Server. Persist the actual
                # selection before the desktop app resumes the unloaded thread.
                settings = {"threadId": thread_id, "model": result["model"]}
                if result.get("reasoningEffort") is not None:
                    settings["effort"] = result["reasoningEffort"]
                request("thread/settings/update", settings)
        except RuntimeError as error:
            raise RuntimeError(f"Created thread {thread_id}, but setup failed: {error}") from error
    return thread_id


def queue_command(executable, thread_id, prompt):
    return [str(executable), "queue", "--thread", thread_id, f"--message={prompt}"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cwd", type=Path, default=Path.cwd(), help="Working directory for the new conversation")
    parser.add_argument("--title", help="Title shown in the desktop sidebar (defaults to the first line of the prompt)")
    parser.add_argument("--model", help="Codex model ID, for example gpt-6-luna")
    parser.add_argument("--effort", "--reasoning-effort", dest="effort", help="Model reasoning effort, for example max")
    inputs = parser.add_mutually_exclusive_group(required=True)
    inputs.add_argument("--prompt", help="First message to submit")
    inputs.add_argument("--prompt-file", type=Path, help="UTF-8 file containing the first message")
    args = parser.parse_args()

    try:
        cwd = args.cwd.resolve(strict=True)
        if not cwd.is_dir():
            raise RuntimeError(f"Working directory is not a directory: {cwd}")
        prompt = args.prompt if args.prompt is not None else args.prompt_file.read_text(encoding="utf-8-sig")
        if not prompt.strip() or "\x00" in prompt:
            raise RuntimeError("The prompt must contain text and cannot contain NUL characters.")
        title = args.title.strip() if args.title is not None else prompt.strip().splitlines()[0][:70]
        if not title:
            raise RuntimeError("The title must contain text.")
        if args.model is not None and not args.model.strip():
            raise RuntimeError("The model ID must contain text.")
        if args.effort is not None and not args.effort.strip():
            raise RuntimeError("The reasoning effort must contain text.")

        executable = desktop_executable()
        env = codex_environment()
        example_command = queue_command(executable, str(uuid.UUID(int=0)), prompt)
        if len(subprocess.list2cmdline(example_command).encode("utf-16-le")) // 2 >= 32767:
            raise RuntimeError("Prompt exceeds the Windows command-line limit. Reference a details file in a shorter prompt.")

        thread_id = create_named_thread(executable, env, cwd, title, args.model, args.effort)
        link = f"codex://threads/{thread_id}"
        # Report the ID immediately so a partial failure can be recovered without
        # creating duplicate conversations.
        print(json.dumps({"thread_id": thread_id, "url": link}, ensure_ascii=False), flush=True)
        selection = {}
        if args.model is not None or args.effort is not None:
            # Read from a fresh App Server after the creator has exited, matching
            # the desktop's persisted startup path and catching model fallback.
            with app_server(executable, env, cwd) as request:
                saved = request("thread/read", {"threadId": thread_id})["thread"]
            verify_selection(saved, args.model, args.effort)
            selection = {"model": saved.get("model"), "reasoning_effort": saved.get("reasoningEffort")}
        try:
            queued = subprocess.run(
                queue_command(executable, thread_id, prompt), cwd=cwd, env=env,
                capture_output=True, encoding="utf-8", timeout=30,
                creationflags=subprocess.CREATE_NO_WINDOW,
            )
        except subprocess.TimeoutExpired as error:
            raise RuntimeError(f"Queue submission timed out for {thread_id}; inspect the thread before retrying.") from error
        if queued.returncode:
            details = queued.stderr.replace(prompt, "[prompt]").strip()
            raise RuntimeError(f"Could not queue the first message for {thread_id} (exit {queued.returncode}): {details}")

        os.startfile(f"codex://threads/wake/{thread_id}")
        time.sleep(1.5)
        os.startfile(link)
        print(json.dumps({"thread_id": thread_id, "status": "queued_and_open_requested", **selection}), flush=True)
        return 0
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as error:
        print(f"Error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
