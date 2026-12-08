#!/usr/bin/env python3
"""Dev-tool status modules for waybar: neovim, claude code, opencode.

Usage: dev-status.py [nvim|claude|opencode]

Each module prints empty text (waybar hides it) when nothing is running.
Text shows the single instance's dir/session, or the newest one plus "+N".
"""

import glob
import html
import json
import os
import sqlite3
import subprocess
import sys

ICONS = {
    "nvim": "",  # nf-linux-neovim
    "claude": "\uec82",  # Claude logo
    "opencode": "",  # nf-oct-terminal
}
MAX_LABEL = 22
HOME = os.path.expanduser("~")


# ── helpers ──────────────────────────────────────────────────────────────


def emit(text="", tooltip="", cls="none"):
    print(json.dumps({"text": text, "tooltip": tooltip, "class": cls}))


def esc(s):
    return html.escape(str(s), quote=False)


def short(s, n=MAX_LABEL):
    s = str(s)
    return s if len(s) <= n else s[: n - 1] + "…"


def tilde(path):
    return "~" + path[len(HOME):] if path == HOME or path.startswith(HOME + "/") else path


def base(path):
    return os.path.basename(path.rstrip("/")) or path


def label_for(items):
    """First item's label, with +N for the rest."""
    first = short(items[0])
    return first if len(items) == 1 else "{} +{}".format(first, len(items) - 1)


def procs():
    """{pid: (ppid, argv, start_ticks)} for every readable process."""
    out = {}
    for d in os.listdir("/proc"):
        if not d.isdigit():
            continue
        try:
            with open("/proc/{}/stat".format(d)) as f:
                stat = f.read()
            with open("/proc/{}/cmdline".format(d), "rb") as f:
                argv = [a.decode(errors="replace") for a in f.read().split(b"\0") if a]
        except OSError:
            continue
        # comm may contain spaces/parens; fields after the last ')' are fixed.
        rest = stat[stat.rfind(")") + 2 :].split()
        out[int(d)] = (int(rest[1]), argv, rest[19])
    return out


def cwd_of(pid):
    try:
        return os.readlink("/proc/{}/cwd".format(pid))
    except OSError:
        return None


def find(table, match):
    """Pids matching `match(argv)` whose parent doesn't also match.

    Collapses wrapper/child pairs (shims, nvim's TUI + --embed server) to one.
    """
    hits = {pid for pid, (_, argv, _) in table.items() if argv and match(argv)}
    return sorted(p for p in hits if table[p][0] not in hits)


def descendants(table, root, match):
    """Deepest matching descendant of root (the process doing the real work)."""
    best = root
    stack = [root]
    while stack:
        cur = stack.pop()
        for pid, (ppid, argv, _) in table.items():
            if ppid == cur and argv and match(argv):
                best = pid
                stack.append(pid)
    return best


# ── neovim ───────────────────────────────────────────────────────────────


def is_nvim(argv):
    return base(argv[0]) == "nvim" and "--headless" not in argv


def nvim_file(pid):
    """Current buffer via the instance's RPC socket; None if unreachable."""
    runtime = os.environ.get("XDG_RUNTIME_DIR", "/run/user/{}".format(os.getuid()))
    for sock in glob.glob("{}/nvim.{}.*".format(runtime, pid)):
        try:
            r = subprocess.run(
                ["nvim", "--server", sock, "--remote-expr", "expand('%:~:.')"],
                capture_output=True, text=True, timeout=0.5,
            )
            return r.stdout.strip() or "[No Name]"
        except Exception:
            pass
    return None


def nvim():
    table = procs()
    instances = []
    for pid in find(table, is_nvim):
        # The --embed child holds the real cwd (it follows :cd); the TUI doesn't.
        server = descendants(table, pid, is_nvim)
        cwd = cwd_of(server)
        if cwd:
            instances.append((pid, server, cwd))
    if not instances:
        return emit()

    instances.sort(key=lambda i: i[0], reverse=True)  # newest first
    lines = ["<b>Neovim ({})</b>".format(len(instances))]
    for _, server, cwd in instances:
        lines.append("  {} {}".format(ICONS["nvim"], esc(tilde(cwd))))
        f = nvim_file(server)
        if f:
            lines.append("      󰈙 {}".format(esc(f)))
    text = "{} {}".format(ICONS["nvim"], esc(label_for([base(c) for _, _, c in instances])))
    emit(text, "\n".join(lines), "running")


# ── claude code ──────────────────────────────────────────────────────────


TAIL_BYTES = 512 * 1024


def ago(ms):
    import time

    secs = max(0, int(time.time() - ms / 1000))
    if secs < 60:
        return "{}s".format(secs)
    if secs < 3600:
        return "{}m".format(secs // 60)
    return "{}h{:02d}m".format(secs // 3600, secs % 3600 // 60)


def claude_transcript(s):
    """Title, last prompt, model, context tokens, branch from the session's jsonl.

    Only the tail is read: Claude Code re-appends title/prompt records, so the
    newest ones are always near the end, and the file can grow large.
    """
    info = {}
    sid = s.get("sessionId")
    if not sid:
        return info
    paths = glob.glob(os.path.join(HOME, ".claude/projects/*/{}.jsonl".format(sid)))
    if not paths:
        return info
    try:
        with open(paths[0], "rb") as f:
            f.seek(0, os.SEEK_END)
            f.seek(max(0, f.tell() - TAIL_BYTES))
            lines = f.read().decode(errors="replace").splitlines()
    except OSError:
        return info

    for line in reversed(lines):
        if '"type"' not in line:
            continue
        try:
            d = json.loads(line)
        except ValueError:
            continue  # first line of the tail is usually cut off
        t = d.get("type")
        if t == "custom-title" and "custom" not in info:
            info["custom"] = d.get("customTitle")
        elif t == "ai-title" and "title" not in info:
            info["title"] = d.get("aiTitle")
        elif t == "last-prompt" and "prompt" not in info:
            info["prompt"] = d.get("lastPrompt")
        elif t == "assistant" and "model" not in info and not d.get("isSidechain"):
            msg = d.get("message") or {}
            u = msg.get("usage") or {}
            info["model"] = msg.get("model")
            info["context"] = sum(
                u.get(k) or 0
                for k in ("input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens")
            )
            info["branch"] = d.get("gitBranch")
        if all(k in info for k in ("custom", "title", "prompt", "model")):
            break
    return info


def claude_title(s, info):
    """User-set name > /rename title > AI title > project folder."""
    if s.get("name") and s.get("nameSource") not in (None, "derived"):
        return s["name"]
    return info.get("custom") or info.get("title") or base(s.get("cwd", "?"))


def claude():
    table = procs()
    sessions = []
    for path in glob.glob(os.path.join(HOME, ".claude/sessions/*.json")):
        try:
            with open(path) as f:
                s = json.load(f)
            pid = int(s["pid"])
        except Exception:
            continue
        # Alive, and the same process (not a recycled pid).
        p = table.get(pid)
        if not p or (s.get("procStart") and str(s["procStart"]) != p[2]):
            continue
        sessions.append(s)
    if not sessions:
        return emit()

    # Busy sessions first, then most recently active.
    sessions.sort(key=lambda s: (s.get("status") == "busy", s.get("statusUpdatedAt", 0)), reverse=True)
    busy = sum(1 for s in sessions if s.get("status") == "busy")

    lines = ["<b>Claude Code</b> · {} session{}, {} busy".format(
        len(sessions), "" if len(sessions) == 1 else "s", busy)]
    titles = []
    for s in sessions:
        info = claude_transcript(s)
        title = claude_title(s, info)
        titles.append(title)
        status = s.get("status", "?")
        dot = "󰪥" if status == "busy" else "󰄰"
        since = " for " + ago(s["statusUpdatedAt"]) if s.get("statusUpdatedAt") else ""

        lines.append("")
        lines.append("{} <b>{}</b>".format(dot, esc(title)))
        lines.append("   {}{}".format(esc(status), since))
        where = tilde(s.get("cwd", "?"))
        if info.get("branch") and info["branch"] != "HEAD":
            where += "  {}".format(info["branch"])
        lines.append("   󰉋 {}".format(esc(where)))
        meta = []
        if info.get("model"):
            meta.append("󰧑 " + info["model"].replace("claude-", ""))
        if info.get("context"):
            meta.append("{:.0f}k ctx".format(info["context"] / 1000))
        if s.get("startedAt"):
            meta.append("up " + ago(s["startedAt"]))
        if meta:
            lines.append("   " + esc("  ·  ".join(meta)))
        if info.get("prompt"):
            lines.append("   <i>» {}</i>".format(esc(short(" ".join(info["prompt"].split()), 60))))

    first = short(titles[0], 30)
    if len(titles) > 1:
        first += " +{}".format(len(titles) - 1)
    text = "{} {}".format(ICONS["claude"], esc(first))
    emit(text, "\n".join(lines), "busy" if busy else "idle")


# ── opencode ─────────────────────────────────────────────────────────────


def is_opencode(argv):
    # Native binary (opencode / opencode.exe via the vite-plus shim), or a
    # JS runtime running its entrypoint. Never match `dev-status.py opencode`.
    exe = argv
    if base(argv[0]) in ("node", "bun") and len(argv) > 1:
        exe = argv[1:]
    name = base(exe[0])
    return name in ("opencode", "opencode.exe") and "serve" not in exe[1:2]


def opencode_session(db, cwd):
    """Newest top-level session for a directory, from either schema."""
    best = None
    for table in ("session_v2", "session"):
        try:
            row = db.execute(
                "SELECT title, time_updated FROM {} WHERE directory = ? AND parent_id IS NULL"
                " ORDER BY time_updated DESC LIMIT 1".format(table),
                (cwd,),
            ).fetchone()
        except sqlite3.Error:
            continue
        if row and (best is None or row[1] > best[1]):
            best = row
    return best[0] if best and best[0] else None


def opencode():
    table = procs()
    instances = [(pid, cwd_of(descendants(table, pid, is_opencode))) for pid in find(table, is_opencode)]
    instances = [(pid, cwd) for pid, cwd in instances if cwd]
    if not instances:
        return emit()

    db = None
    path = os.path.join(HOME, ".local/share/opencode/opencode.db")
    try:
        db = sqlite3.connect("file:{}?mode=ro".format(path), uri=True, timeout=0.5)
    except sqlite3.Error:
        pass

    instances.sort(key=lambda i: i[0], reverse=True)
    lines = ["<b>OpenCode ({})</b>".format(len(instances))]
    labels = []
    for _, cwd in instances:
        title = opencode_session(db, cwd) if db else None
        labels.append(title or base(cwd))
        lines.append("  󰍩 <b>{}</b>".format(esc(title or "(new session)")))
        lines.append("      {}".format(esc(tilde(cwd))))
    text = "{} {}".format(ICONS["opencode"], esc(label_for(labels)))
    emit(text, "\n".join(lines), "running")


if __name__ == "__main__":
    {"nvim": nvim, "claude": claude, "opencode": opencode}.get(
        sys.argv[1] if len(sys.argv) > 1 else "nvim", nvim
    )()
