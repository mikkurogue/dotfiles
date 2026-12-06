#!/usr/bin/env python3
"""Rex (superlogical) status modules for waybar.

Split into three blocks: server, sessions, clients.
Usage: rex-status.py [server|sessions|clients]

Each probe never starts a server (--autostart=false) and excludes its own
transient CLI connection so counts stay stable.
"""

import json
import subprocess
import sys

ICON_SERVER = "󰊲"
ICON_SESSIONS = "󰺢"
ICON_CLIENTS = "󰂆"

QUERY = (
    "return {"
    ' sessions = rex.call("session.list"),'
    ' clients  = rex.call("client.list"),'
    ' status   = rex.call("server.status"),'
    "}"
)


def emit(text, tooltip, cls):
    print(json.dumps({"text": text, "tooltip": tooltip, "class": cls}))


def info_lines(status):
    if not status:
        return ["<b>Rex server</b> · online", ""]
    return [
        "<b>Rex server</b> · online",
        "",
        "host  " + str(status.get("host_id", ""))[:8],
        "api   rev {}".format(status.get("api_revision", "?")),
        "",
    ]


def sessions_block(sessions):
    out = ["<b>Sessions ({})</b>".format(len(sessions))]
    if sessions:
        out += ["  · " + str(s.get("label") or s.get("session_id") or "?") for s in sessions]
    else:
        out.append("  (none)")
    return out


def clients_block(clients):
    out = ["<b>Connected clients ({})</b>".format(len(clients))]
    if clients:
        for c in clients:
            info = c.get("info") or {}
            name = info.get("label") or info.get("name") or "?"
            out.append(
                "  · {} ({}, {}, v{})".format(
                    name, info.get("kind", "?"), info.get("platform", "?"), info.get("version", "?")
                )
            )
    else:
        out.append("  (none)")
    return out


def main():
    part = sys.argv[1] if len(sys.argv) > 1 else "server"
    if part not in ("server", "sessions", "clients"):
        part = "server"
    icon = {"server": ICON_SERVER, "sessions": ICON_SESSIONS, "clients": ICON_CLIENTS}[part]

    try:
        proc = subprocess.Popen(
            ["rex", "--autostart=false", "--timeout=2s", "do", "-e", QUERY, "--json"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        )
        out, _ = proc.communicate(timeout=4)
        data = json.loads(out)
    except Exception:
        emit(icon, "Rex server unreachable", "offline")
        return

    sessions = (data.get("sessions") or {}).get("sessions") or []
    raw = (data.get("clients") or {}).get("clients") or []
    status = data.get("status") or {}

    # Drop this probe's own transient CLI connection so the count is stable.
    clients = [
        c
        for c in raw
        if c.get("connection_state") == "connected"
        and (c.get("principal") or {}).get("pid") != proc.pid
    ]

    if part == "server":
        tooltip = "\n".join(
            info_lines(status) + sessions_block(sessions) + [""] + clients_block(clients)
        )
        text = icon
    elif part == "sessions":
        tooltip = "\n".join(info_lines(status) + sessions_block(sessions))
        text = "{} {}".format(icon, len(sessions))
    else:
        tooltip = "\n".join(info_lines(status) + clients_block(clients))
        text = "{} {}".format(icon, len(clients))

    emit(text, tooltip, "online")


if __name__ == "__main__":
    main()
