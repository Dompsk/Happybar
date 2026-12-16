"""Connect the installed Happybar helper to local AI clients."""
import json
import os
from pathlib import Path
import shlex
import tempfile


def atomic_write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as staged:
        staged.write(data)
    os.replace(staged.name, path)


def connect(path, provider, events):
    settings = json.loads(path.read_text()) if path.exists() else {}
    hooks = settings.setdefault("hooks", {})
    for event in events:
        groups = hooks.setdefault(event, [])
        command = f"{shlex.quote(str(helper))} {provider}"
        if not any(h.get("command") == command for g in groups for h in g.get("hooks", [])):
            groups.append({"hooks": [{"type": "command", "command": command}]})
    if provider == "claude":
        settings.setdefault("statusLine", {"type": "command", "command": f"{shlex.quote(str(helper))} claude-status"})
    atomic_write(path, (json.dumps(settings, ensure_ascii=False, indent=2) + "\n").encode())
    print("Connected", provider)


def connect_antigravity(path):
    hooks = json.loads(path.read_text()) if path.exists() else {}
    command = f"{shlex.quote(str(helper))} antigravity"
    # Antigravity reads a top-level named hook set from its own hooks.json;
    # other keys (and other named sets) are preserved, and re-running replaces
    # the happybar set instead of appending duplicates.
    hooks["happybar"] = {
        "PreInvocation": [{"type": "command", "command": command, "timeout": 10}],
        "PreToolUse": [{"matcher": "*", "hooks": [{"type": "command", "command": command, "timeout": 10}]}],
        "Stop": [{"type": "command", "command": command, "timeout": 10}],
    }
    atomic_write(path, (json.dumps(hooks, ensure_ascii=False, indent=2) + "\n").encode())
    print("Connected antigravity")


if __name__ == "__main__":
    home = Path.home()
    contents = Path("/Applications/Happybar.app/Contents")
    helper = contents / "MacOS/HappybarActivity"
    if not os.access(helper, os.X_OK):
        raise SystemExit("Install the Happybar app first.")
    common = ["UserPromptSubmit", "PreToolUse", "Stop"]
    connect(Path(os.getenv("CLAUDE_CONFIG_DIR", home / ".claude")) / "settings.json", "claude", common + ["StopFailure"])
    connect(Path(os.getenv("CODEX_HOME", home / ".codex")) / "hooks.json", "codex", common + ["Interrupt"])
    connect(home / ".gemini/settings.json", "gemini", ["BeforeAgent", "BeforeTool", "AfterAgent"])
    connect_antigravity(home / ".gemini/config/hooks.json")
    plugin = Path(os.getenv("XDG_CONFIG_HOME", home / ".config")) / "opencode/plugins/happybar-activity.js"
    atomic_write(plugin, (contents / "Resources/ai-activity/happybar.js").read_bytes())
    print("Connected opencode")
