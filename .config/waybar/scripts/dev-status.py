#!/usr/bin/env python3
"""Dev-tool status modules for waybar: neovim, claude code, opencode,
lazygit, and the git/jj repos your terminals are sitting in.

Usage: dev-status.py [nvim|claude|opencode|lazygit|repo]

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
    "lazygit": "\U000f02a2",  # nf-md-git
    "git": "",  # nf-dev-git_branch
    "jj": "\U000f00c0",  # nf-md-bookmark
}
SHELLS = ("fish", "zsh", "bash", "nu", "sh", "dash", "xonsh", "elvish")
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


# ── git / jj ─────────────────────────────────────────────────────────────


def run(argv, timeout=1.0):
    try:
        r = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
        return r.stdout if r.returncode == 0 else None
    except Exception:
        return None


def repo_root(path):
    """(root, kind) of the repo containing path; jj wins over a colocated git."""
    cur = path
    while True:
        if os.path.isdir(os.path.join(cur, ".jj")):
            return cur, "jj"
        if os.path.exists(os.path.join(cur, ".git")):
            return cur, "git"
        parent = os.path.dirname(cur)
        if parent == cur:
            return None, None
        cur = parent


JJ_TEMPLATE = (
    'if(current_working_copy, "@", "b") ++ "\\t" ++ change_id.shortest(8) ++ "\\t"'
    ' ++ commit_id.short(8) ++ "\\t" ++ bookmarks.map(|b| b.name()).join(" ") ++ "\\t"'
    ' ++ if(empty, "empty") ++ "\\t" ++ if(conflict, "conflict") ++ "\\t"'
    ' ++ description.first_line() ++ "\\n"'
)


def jj_info(root):
    """@'s change/commit ids, and the nearest bookmark at or below it.

    --ignore-working-copy: never snapshot or take the working-copy lock from a
    status bar poll; the ids of @ are stable either way.
    """
    out = run(["jj", "-R", root, "--ignore-working-copy", "--no-pager", "--color=never",
               "log", "--no-graph", "-r", "@ | heads(::@ & bookmarks())", "-T", JJ_TEMPLATE])
    if out is None:
        return None
    info = {"kind": "jj"}
    for line in out.splitlines():
        f = (line.split("\t", 6) + [""] * 7)[:7]
        if f[0] == "@":
            info.update(change=f[1], commit=f[2], empty=bool(f[4]),
                        conflict=bool(f[5]), desc=f[6])
            if f[3]:
                info["bookmark"], info["on_bookmark"] = f[3], True
        elif "bookmark" not in info and f[3]:
            info["bookmark"], info["on_bookmark"] = f[3], False
    return info if "change" in info else None


def git_info(root):
    """Branch (or detached sha), ahead/behind, changed-file count."""
    out = run(["git", "-C", root, "--no-optional-locks", "status",
               "--porcelain=v2", "--branch"])
    if out is None:
        return None
    info = {"kind": "git", "dirty": 0}
    for line in out.splitlines():
        if line.startswith("# branch.oid "):
            info["commit"] = line.split()[2][:8]
        elif line.startswith("# branch.head "):
            head = line.split(" ", 2)[2]
            if head != "(detached)":
                info["branch"] = head
        elif line.startswith("# branch.ab "):
            a, b = line.split()[2:4]
            info["ahead"], info["behind"] = int(a), -int(b)
        elif not line.startswith("#"):
            info["dirty"] += 1
    return info


def vcs_info(root, kind):
    info = jj_info(root) if kind == "jj" else git_info(root)
    if info:
        info["root"] = root
    return info


def ref_label(info):
    """Short ref for the bar: bookmark/branch, else the change/commit id."""
    if info["kind"] == "jj":
        if info.get("bookmark"):
            b = info["bookmark"].split()[0]
            return b if info["on_bookmark"] else b + "+"
        return info["change"]
    return info.get("branch") or info.get("commit", "?")


def ref_lines(info, indent="      "):
    """Tooltip detail lines for one repo."""
    lines = []
    if info["kind"] == "jj":
        rev = "@ {}  {}".format(info["change"], info["commit"])
        flags = [f for f in ("empty", "conflict") if info.get(f)]
        if flags:
            rev += "  ({})".format(", ".join(flags))
        lines.append("{}{} {}".format(indent, ICONS["jj"], esc(info.get("bookmark") or "(no bookmark)")
                                      + ("" if info.get("on_bookmark") or not info.get("bookmark") else " <i>(ancestor)</i>")))
        lines.append("{}󰜘 {}".format(indent, esc(rev)))
        lines.append("{}<i>{}</i>".format(indent, esc(short(info.get("desc") or "(no description set)", 60))))
    else:
        ref = info.get("branch") or "(detached)"
        extra = []
        if info.get("ahead"):
            extra.append("↑{}".format(info["ahead"]))
        if info.get("behind"):
            extra.append("↓{}".format(info["behind"]))
        lines.append("{}{} {}  {}{}".format(indent, ICONS["git"], esc(ref), info.get("commit", ""),
                                            "  " + " ".join(extra) if extra else ""))
        lines.append("{}{}".format(indent, "clean" if not info["dirty"] else
                                   "{} changed file{}".format(info["dirty"], "" if info["dirty"] == 1 else "s")))
    return lines


def repos_for(cwds):
    """[(info, [cwd, ...])] in first-seen order, one entry per repo root."""
    by_root = {}
    for cwd in cwds:
        root, kind = repo_root(cwd)
        if not root:
            continue
        if root not in by_root:
            by_root[root] = (kind, [])
        by_root[root][1].append(cwd)
    out = []
    for root, (kind, where) in by_root.items():
        info = vcs_info(root, kind)
        if info:
            out.append((info, where))
    return out


def repo_label(info):
    return "{}  {}".format(short(base(info["root"]), 16), short(ref_label(info), 20))


def repo_class(repos):
    for info, _ in repos:
        if info.get("conflict"):
            return "conflict"
    for info, _ in repos:
        if info.get("dirty") or (info["kind"] == "jj" and not info.get("empty")):
            return "dirty"
    return "clean"


# ── lazygit ──────────────────────────────────────────────────────────────


def is_lazygit(argv):
    return base(argv[0]) == "lazygit"


def lazygit():
    table = procs()
    cwds = [c for c in (cwd_of(p) for p in sorted(find(table, is_lazygit), reverse=True)) if c]
    if not cwds:
        return emit()
    repos = repos_for(cwds)
    lines = ["<b>Lazygit ({})</b>".format(len(cwds))]
    for info, where in repos:
        lines.append("  {} <b>{}</b>".format(ICONS["lazygit"], esc(tilde(info["root"]))))
        lines += ref_lines(info)
    if repos:
        label = repo_label(repos[0][0]) + (" +{}".format(len(repos) - 1) if len(repos) > 1 else "")
    else:
        label = short(base(cwds[0]))
    emit("{} {}".format(ICONS["lazygit"], esc(label)), "\n".join(lines), "running")


# ── terminal repos ───────────────────────────────────────────────────────


def tty_of(pid):
    try:
        t = os.readlink("/proc/{}/fd/0".format(pid))
    except OSError:
        return None
    return t if t.startswith("/dev/pts/") else None


def tty_activity(tty):
    """Last input/output time on a pty: the kernel bumps its atime/mtime."""
    try:
        st = os.stat(tty)
        return max(st.st_atime, st.st_mtime)
    except OSError:
        return 0


def repo():
    """Repos that interactive terminal shells are cd'd into.

    One shell per pty (the outermost), most recently active terminal first,
    so the bar label follows whichever terminal you last typed in.
    """
    table = procs()
    is_shell = lambda argv: base(argv[0].lstrip("-")) in SHELLS
    shells = {}
    for pid in find(table, is_shell):
        tty = tty_of(pid)
        if tty and tty not in shells:
            cwd = cwd_of(pid)
            if cwd:
                shells[tty] = cwd
    order = sorted(shells, key=tty_activity, reverse=True)
    repos = repos_for([shells[t] for t in order])
    if not repos:
        return emit()

    lines = ["<b>Terminal repos ({})</b>".format(len(repos))]
    for info, where in repos:
        icon = ICONS["jj"] if info["kind"] == "jj" else ICONS["git"]
        lines.append("")
        lines.append("{} <b>{}</b>  <i>{}</i>".format(icon, esc(base(info["root"])), info["kind"]))
        lines.append("      󰉋 {}".format(esc(tilde(info["root"]))))
        lines += ref_lines(info)
        if len(where) > 1:
            lines.append("      {} terminals here".format(len(where)))

    first = repos[0][0]
    icon = ICONS["jj"] if first["kind"] == "jj" else ICONS["git"]
    label = repo_label(first) + (" +{}".format(len(repos) - 1) if len(repos) > 1 else "")
    emit("{} {}".format(icon, esc(label)), "\n".join(lines), repo_class(repos))


if __name__ == "__main__":
    {"nvim": nvim, "claude": claude, "opencode": opencode,
     "lazygit": lazygit, "repo": repo}.get(
        sys.argv[1] if len(sys.argv) > 1 else "nvim", nvim
    )()
