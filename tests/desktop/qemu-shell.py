#!/usr/bin/env python3
"""Drive the MahaDevan's OS live session in QEMU to test MahaShell (M4).

The shell is a graphical program, so the only honest way to test it is to boot
the ISO, log in, act on the real Hyprland session and capture what the screen
shows. This script keeps one QEMU running and lets each step be a separate
invocation, so a failure mid-way leaves the VM available for inspection.

    qemu-shell.py boot [ISO]        start QEMU (UEFI, 4 GiB, virtio-vga, no display)
    qemu-shell.py login             wait for the serial getty and log in as liveuser
    qemu-shell.py cmd "COMMAND"     run a command in the live session, print its output
    qemu-shell.py shot NAME         screendump to tests/evidence/<date>/m4/NAME.png
    qemu-shell.py key COMBO         QEMU sendkey (e.g. "ret", "meta_l")
    qemu-shell.py move X Y          hyprctl dispatch movecursor
    qemu-shell.py click X Y [lb]    move there and inject a real QEMU mouse button
    qemu-shell.py stop              quit the VM

Everything is non-destructive: the ISO is attached read-only and no host device
is touched. State (sockets, pid, serial log) lives in build/qemu-shell/.
"""

import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ISO_DIR = ROOT / "out"
STATE = ROOT / "build" / "qemu-shell"
EVIDENCE = Path(os.environ.get(
    "EVIDENCE_DIR", ROOT / "tests" / "evidence" / time.strftime("%Y-%m-%d") / "m4"))
SER_SOCK = STATE / "serial.sock"
MON_SOCK = STATE / "monitor.sock"
QMP_SOCK = STATE / "qmp.sock"
PIDFILE = STATE / "qemu.pid"
LOG = EVIDENCE / "serial.log"
LIVE_USER = os.environ.get("LIVE_USER", "liveuser")
LIVE_PASS = os.environ.get("LIVE_PASS", "live")
ANSI = re.compile(rb"\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07]*\x07|\x1b[()][B0]")


def die(msg):
    print(msg, file=sys.stderr)
    raise SystemExit(1)


def latest_iso():
    isos = sorted(ISO_DIR.glob("mahadevanos-*.iso"))
    if not isos:
        die(f"no ISO in {ISO_DIR}; run scripts/build-iso.sh first")
    return isos[-1]


def ovmf():
    for code in ("/usr/share/edk2/x64/OVMF_CODE.4m.fd",
                 "/usr/share/edk2-ovmf/x64/OVMF_CODE.fd",
                 "/usr/share/OVMF/OVMF_CODE.fd",
                 "/usr/share/edk2/x64/OVMF_CODE.fd"):
        p = Path(code)
        if p.is_file():
            vars_src = Path(str(p).replace("CODE", "VARS"))
            if vars_src.is_file():
                return p, vars_src
    die("OVMF firmware not found (pacman -S edk2-ovmf)")


def monitor(cmd, timeout=10.0):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    s.connect(str(MON_SOCK))
    time.sleep(0.15)
    s.sendall((cmd + "\n").encode())
    time.sleep(0.35)
    try:
        out = s.recv(65536).decode("utf-8", "replace")
    except TimeoutError:
        out = ""
    s.close()
    return out


def serial_connect(retries=40):
    for _ in range(retries):
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(str(SER_SOCK))
            s.settimeout(0.5)
            return s
        except OSError:
            time.sleep(0.25)
    die("serial socket unavailable (is the VM running? qemu-shell.py boot)")


def read_until(sock, marker, timeout, log=None):
    """Read until `marker` (bytes) appears; mirror everything into the log."""
    buf = b""
    deadline = time.time() + timeout
    while time.time() < deadline:
        try:
            data = sock.recv(65536)
        except socket.timeout:
            continue
        except OSError:
            break
        if not data:
            break
        if log:
            with open(log, "ab") as fh:
                fh.write(data)
        buf += data
        if marker in buf:
            return buf
    return buf


def plain(data):
    return ANSI.sub(b"", data).decode("utf-8", "replace").replace("\r", "")


def cmd_boot(argv):
    STATE.mkdir(parents=True, exist_ok=True)
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    iso = Path(argv[0]).resolve() if argv else latest_iso()
    if PIDFILE.exists():
        die(f"a VM is already running (pid {PIDFILE.read_text().strip()}); use stop")
    code, vars_src = ovmf()
    vars_path = STATE / "OVMF_VARS.fd"
    shutil.copyfile(vars_src, vars_path)
    for p in (SER_SOCK, MON_SOCK):
        p.unlink(missing_ok=True)
    LOG.write_text("")
    args = ["qemu-system-x86_64", "-smp", "4", "-m", "4096", "-machine", "q35"]
    if os.access("/dev/kvm", os.W_OK):
        args += ["-enable-kvm", "-cpu", "host"]
    args += [
        "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
        "-drive", f"if=pflash,format=raw,file={vars_path}",
        "-cdrom", str(iso), "-boot", "d",
        "-device", "virtio-vga", "-display", "none",
        # A USB tablet gives the guest a real absolute pointer, so the driver
        # can click panel controls instead of only talking to them over IPC.
        # A named id gives the pointer a stable QOM path for QMP input events.
        "-usb", "-device", "usb-tablet,id=tablet",
        "-device", "virtio-net-pci,netdev=n0", "-netdev", "user,id=n0",
        "-serial", f"unix:{SER_SOCK},server,nowait",
        "-monitor", f"unix:{MON_SOCK},server,nowait",
        # Pointer input is a QMP command only; HMP has no input-send-event here.
        "-qmp", f"unix:{QMP_SOCK},server,nowait",
        "-pidfile", str(PIDFILE), "-daemonize",
    ]
    subprocess.run(args, check=True)
    print(f"booting {iso.name} (pid {PIDFILE.read_text().strip()}); "
          f"serial log {LOG}")
    cmd_login([])


def cmd_login(_argv):
    sock = serial_connect()
    print("waiting for the serial getty ...", flush=True)
    if b"login:" not in read_until(sock, b"login:", 600, LOG):
        die("login prompt never appeared; inspect " + str(LOG))
    time.sleep(0.4)
    sock.sendall(f"{LIVE_USER}\n".encode())
    if b"Password:" not in read_until(sock, b"Password:", 120, LOG):
        die("no password prompt")
    time.sleep(0.3)
    sock.sendall(f"{LIVE_PASS}\n".encode())
    time.sleep(3)
    # A logged-in shell must echo a marker back; that proves the login worked.
    sock.sendall(b"echo LOGIN-OK\n")
    out = read_until(sock, b"LOGIN-OK", 90, LOG)
    if b"LOGIN-OK" not in out:
        die("login failed; inspect " + str(LOG))
    # No echo: the markers typed into the terminal would otherwise be parsed as
    # command output as well.
    sock.sendall(b"stty -echo; export XDG_RUNTIME_DIR=/run/user/1000\n")
    time.sleep(1.0)
    sock.close()
    print("logged in as " + LIVE_USER)
    wait_session()


def wait_session(timeout=300):
    """Wait until Hyprland and the shell are up, so a shot is not of a blank screen."""
    deadline = time.time() + timeout
    while time.time() < deadline:
        out = run_cmd("pgrep -x Hyprland >/dev/null && pgrep -f 'quickshell|qs -p' "
                      ">/dev/null && echo SHELL-UP || echo not-yet", timeout=30)
        if "SHELL-UP" in out:
            print("Hyprland + MahaShell are running")
            return
        time.sleep(5)
    print("warning: Hyprland/MahaShell did not report up; continuing", file=sys.stderr)


def run_cmd(command, timeout=90):
    sock = serial_connect()
    marker = b"SHELLTEST-END-" + str(int(time.time() * 1000) % 100000).encode()
    line = (f"printf '\\n===SHELLTEST-BEGIN===\\n'; {command}; "
            f"printf '\\n===SHELLTEST-END---\\n'; printf '{marker.decode()}\\n'\n")
    sock.sendall(line.encode())
    out = read_until(sock, marker, timeout, LOG)
    sock.close()
    text = plain(out)
    m = re.search(r"===SHELLTEST-BEGIN===\n(.*?)===SHELLTEST-END---", text, re.S)
    return (m.group(1) if m else text)


def cmd_cmd(argv):
    if not argv:
        die('usage: qemu-shell.py cmd "COMMAND"')
    out = run_cmd(" ".join(argv))
    print(out.rstrip("\n"))


def cmd_shot(argv):
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    name = argv[0] if argv else "shot"
    path = EVIDENCE / (name if name.endswith(".png") else name + ".png")
    path.unlink(missing_ok=True)
    monitor(f"screendump {path}")
    if not path.is_file() or path.stat().st_size == 0:
        die(f"screendump produced nothing at {path}")
    print(path)


def cmd_key(argv):
    if not argv:
        die("usage: qemu-shell.py key COMBO")
    monitor("sendkey " + argv[0])


# Screen size of the running VM, read from the Hyprland monitor. The absolute
# pointer device QEMU exposes (vmmouse) uses a 0..32767 range, so a pixel
# position has to be scaled before it is injected.
SCREEN = None


def screen_size():
    global SCREEN
    if SCREEN is None:
        out = run_cmd("export WAYLAND_DISPLAY=wayland-1; hyprctl monitors -j")
        try:
            monitors = json.loads(out[out.index("["):out.rindex("]") + 1])
            SCREEN = (int(monitors[0]["width"]), int(monitors[0]["height"]))
        except (ValueError, KeyError, IndexError):
            SCREEN = (1280, 800)
    return SCREEN


# QEMU path of the usb-tablet. Without naming it, input-send-event goes to the
# PS/2 mouse, which has no absolute axes, and the pointer never moves. The
# anonymous device index changes between boots, so it is read from the QOM tree.
TABLET = os.environ.get("QEMU_TABLET", "")


def tablet_path():
    global TABLET
    if not TABLET:
        # The QOM tree prints one path segment per line, indented by depth, so
        # the full device path is the stack of segments, not the leaf.
        stack = []
        for line in monitor("info qom-tree").splitlines():
            m = re.match(r"^( *)(/[^ ]+)(?: \(([^)]+)\))?", line)
            if not m:
                continue
            depth, name, kind = len(m.group(1)) // 2, m.group(2), m.group(3)
            stack = stack[:depth]
            stack.append(name)
            if kind == "usb-tablet":
                TABLET = "".join(stack)
                break
        if not TABLET:
            die("usb-tablet not found; is the VM booted by this script?")
    return TABLET


SESSION = ("export WAYLAND_DISPLAY=wayland-1; "
           "export HYPRLAND_INSTANCE_SIGNATURE=$(ls /run/user/1000/hypr | head -1); ")


def cursor_pos():
    out = run_cmd(SESSION + "hyprctl cursorpos")
    m = re.search(r"(-?\d+)\s*,\s*(-?\d+)", out)
    return (int(m.group(1)), int(m.group(2))) if m else (None, None)


def move_to(x, y):
    """Move the pointer with the PS/2 relative mouse, correcting until it lands.

    The tablet's absolute axis needs a QMP input-send-event, and this QEMU aborts
    when one is addressed to it; HMP only offers relative motion. A few
    corrections make the landing point exact.
    """
    for _ in range(8):
        cx, cy = cursor_pos()
        if cx is None:
            break
        dx, dy = int(x) - cx, int(y) - cy
        if abs(dx) <= 1 and abs(dy) <= 1:
            return True
        monitor(f"mouse_move {dx} {dy}")
        time.sleep(0.12)
    cx, cy = cursor_pos()
    print(f"warning: pointer at {cx},{cy}, wanted {x},{y}", file=sys.stderr)
    return False


KEYNAMES = {
    " ": "spc", "-": "minus", ".": "dot", "/": "slash", "_": "shift-minus",
    "enter": "ret", "tab": "tab", "esc": "esc",
}


def cmd_type(argv):
    """Type text into the focused window through QEMU's emulated keyboard."""
    text = " ".join(argv)
    for ch in text:
        key = KEYNAMES.get(ch)
        if key is None:
            if ch.isalpha() or ch.isdigit():
                key = ch
            elif ch.isupper():
                key = "shift-" + ch.lower()
            else:
                continue
        monitor("sendkey " + key)
        time.sleep(0.05)


def cmd_move(argv):
    move_to(int(argv[0]), int(argv[1]))


def cmd_click(argv):
    if len(argv) < 2:
        die("usage: qemu-shell.py click X Y [button]")
    button = argv[2] if len(argv) > 2 else "left"
    if button not in ("left", "middle", "right"):
        die("button must be left, middle or right")
    move_to(int(argv[0]), int(argv[1]))
    time.sleep(0.3)
    code = {"left": 1, "middle": 2, "right": 4}[button]
    monitor(f"mouse_button {code}")
    time.sleep(0.15)
    monitor("mouse_button 0")


def cmd_put(argv):
    """Copy a local file into the guest over the serial console (base64).

    Used to try a fix in the running session before rebuilding the ISO; the
    console is slow, so the payload goes in short lines with a pause between
    them or the guest tty drops input.
    """
    if len(argv) < 2:
        die("usage: qemu-shell.py put LOCAL REMOTE")
    import base64
    local, remote = Path(argv[0]), argv[1]
    payload = base64.b64encode(local.read_bytes()).decode()
    # The payload is written where the live user may write (the destination is
    # root-owned), then moved into place through the live session's sudo.
    tmp = "/tmp/" + Path(remote).name
    sock = serial_connect()
    sock.sendall(f"base64 -d > {tmp} << 'MAHAEOF'\n".encode())
    time.sleep(0.3)
    for i in range(0, len(payload), 76):
        sock.sendall((payload[i:i + 76] + "\n").encode())
        time.sleep(0.03)
    sock.sendall(b"MAHAEOF\n")
    out = read_until(sock, b"MAHAEOF\r\n", 30, LOG)
    sock.close()
    time.sleep(0.5)
    res = run_cmd(f"test -s {tmp} && sudo cp {tmp} {remote} && ls -l {remote}",
                  timeout=90)
    print(res.strip())


def cmd_stop(_argv):
    if MON_SOCK.exists():
        try:
            monitor("quit", timeout=3)
        except OSError:
            pass
    if PIDFILE.exists():
        pid = PIDFILE.read_text().strip()
        time.sleep(1)
        subprocess.run(["kill", pid], check=False)
        if Path(f"/proc/{pid}").exists():
            subprocess.run(["kill", "-9", pid], check=False)
        PIDFILE.unlink(missing_ok=True)
    print("stopped")


COMMANDS = {
    "boot": cmd_boot,
    "login": cmd_login,
    "cmd": cmd_cmd,
    "shot": cmd_shot,
    "key": cmd_key,
    "move": cmd_move,
    "click": cmd_click,
    "type": cmd_type,
    "put": cmd_put,
    "stop": cmd_stop,
}

if __name__ == "__main__":
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        print(__doc__)
        raise SystemExit(2)
    COMMANDS[sys.argv[1]](sys.argv[2:])
