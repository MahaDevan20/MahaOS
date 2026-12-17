#!/usr/bin/env python3
"""Log into a QEMU serial console and run a shell script from the host.

Usage: qemu-serial-run.py SOCKET LOG PAYLOAD [SUMMARY]

The payload is base64-encoded and written to /tmp/remote-payload.sh in the guest,
then executed with sudo (the live user has passwordless sudo). Every guest byte
is mirrored into LOG; SUMMARY gets the payload output between its BEGIN/END
markers only.
"""
import base64
import os
import re
import socket
import sys
import time

SOCK, LOG, PAYLOAD = sys.argv[1], sys.argv[2], sys.argv[3]
SUMMARY = sys.argv[4] if len(sys.argv) > 4 else ""
USER = os.environ.get("LIVE_USER", "liveuser")
PASSWORD = os.environ.get("LIVE_PASS", "live")
LOGIN_TIMEOUT = float(os.environ.get("LOGIN_TIMEOUT", "420"))
# Installed systems expose GRUB on ttyS0 (GRUB_TERMINAL_* in
# configs/grub/grub-defaults). GRUB_DOWN is how many Down presses to send before
# Enter, i.e. the index of the entry to boot; unset/-1 means "do not touch the
# menu" (the live ISO's loader is systemd-boot). With GRUB_DISABLE_SUBMENU=y
# every kernel contributes three entries -- default, fallback initramfs,
# recovery -- so 0 is the regular linux kernel and 3 is linux-lts;
# tests/install/gui-install-audit.sh asserts that layout on the installed
# grub.cfg before the boot test relies on it.
# A snapshot boot lives two levels down: Enter opens the highlighted submenu
# (grub-btrfs' "Snapshots"), GRUB_SUB_DOWN selects the snapshot row, Enter opens
# that snapshot's kernel menu and GRUB_LEAF selects the kernel before the final
# Enter boots. tests/install/snapshots-check.sh prints the plan
# ("down N right 1 subdown M leaf L") from grub.cfg and grub-btrfs.cfg.
# GRUB_LEAF=-1 boots whatever is highlighted after GRUB_SUB_DOWN.
GRUB_DOWN = int(os.environ.get("GRUB_DOWN", "-1"))
GRUB_RIGHT = int(os.environ.get("GRUB_RIGHT", "0"))
GRUB_SUB_DOWN = int(os.environ.get("GRUB_SUB_DOWN", "0"))
GRUB_LEAF = int(os.environ.get("GRUB_LEAF", "-1"))
# The live session needs sudo (passwordless there); an installed system must not,
# so its checks run unprivileged.
USE_SUDO = os.environ.get("USE_SUDO", "1") != "0"
# Shell assignments to hand to the payload (e.g. "INSTALL_PASS='secret'").
REMOTE_ENV = os.environ.get("REMOTE_ENV", "").strip()
# Passphrase for an encrypted (EXPERIMENTAL LUKS1) installed disk. GRUB asks
# for it to read /boot, then the initramfs encrypt hook asks again to map the
# root device; answer each prompt as it appears on the serial console.
LUKS_PASS = os.environ.get("LUKS_PASS", "")
# QEMU monitor socket: the initramfs encrypt hook asks for the passphrase through
# Plymouth on the graphical console (not the serial one), so the driver types it
# there with monitor sendkey commands.
QEMU_MON = os.environ.get("QEMU_MON", "")
RUN_TIMEOUT = float(os.environ.get("RUN_TIMEOUT", "3600"))
ANSI = re.compile(rb"\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07]*\x07|\x1b[()][B0]")

log = open(LOG, "ab", buffering=0)
seen = b""


def connect(path, tries=240):
    for _ in range(tries):
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(path)
            s.settimeout(0.5)
            return s
        except OSError:
            time.sleep(0.25)
    print("serial socket unavailable", file=sys.stderr)
    raise SystemExit(3)


def pump():
    global seen
    try:
        data = sock.recv(65536)
    except (socket.timeout, OSError):
        return b""
    if data:
        log.write(data)
        seen += data
    return data


def wait_for(patterns, timeout, label):
    deadline = time.time() + timeout
    while time.time() < deadline:
        pump()
        for pat in patterns:
            if pat in seen:
                return pat
    print(f"timeout waiting for {label}", file=sys.stderr)
    return None


def send(text):
    sock.sendall(text.encode())


def wait_prompt(timeout, tail=4096):
    deadline = time.time() + timeout
    while time.time() < deadline:
        pump()
        if b"]$ " in seen[-tail:]:
            return True
    return False


def plain(data):
    return ANSI.sub(b"", data).decode("utf-8", "replace").replace("\r", "")


def key_name(char):
    names = {" ": "spc", "-": "minus", ".": "dot", "/": "slash", "_": "shift-minus"}
    if char in names:
        return names[char]
    if char.isdigit() or char.islower():
        return char
    if char.isalpha():
        return "shift-" + char.lower()
    raise SystemExit(f"no key mapping for {char!r} in LUKS_PASS")


def monitor_cmd(command, settle=0.12):
    s = connect(QEMU_MON)
    time.sleep(0.05)
    s.sendall((command + "\n").encode())
    time.sleep(settle)
    try:
        s.recv(65536)
    except OSError:
        pass
    s.close()


def type_on_screen(text):
    for char in text:
        monitor_cmd(f"sendkey {key_name(char)}")
    monitor_cmd("sendkey ret")


sock = connect(SOCK)

luks_base = 0
if GRUB_DOWN >= 0:
    # The menu is printed on the serial console; wait for it, then pick an entry
    # with real ANSI arrow keys so the selection is exactly what a user does.
    # On an encrypted (EXPERIMENTAL LUKS1) disk GRUB_ENABLE_CRYPTODISK=y makes
    # GRUB ask for the passphrase BEFORE it can read grub.cfg and draw the
    # menu, so answer any such prompt while waiting for the menu.
    menu_seen = False
    grub_deadline = time.time() + LOGIN_TIMEOUT
    grub_offset = 0
    while time.time() < grub_deadline:
        pump()
        if LUKS_PASS:
            chunk = seen[grub_offset:]
            m = re.search(rb"(?i)enter passphrase[^\r\n]*", chunk)
            if m:
                time.sleep(0.3)
                send(LUKS_PASS + "\n")
                grub_offset += m.end()
                continue
        if b"MahaOS" in seen or b"GNU GRUB" in seen:
            menu_seen = True
            break
    if not menu_seen:
        print("GRUB menu never appeared on the serial console", file=sys.stderr)
    else:
        # "GNU GRUB version" is printed before the entry list is drawn; arrow
        # keys sent in that gap are lost and GRUB boots the default entry.
        wait_for([b"with Linux", b"Snapshots"], 20, "GRUB menu entries")
        time.sleep(0.5)
        for _ in range(GRUB_DOWN):
            sock.sendall(b"\x1b[B")  # Down
            time.sleep(0.4)
        for _ in range(GRUB_RIGHT):
            sock.sendall(b"\r")  # Enter: open the highlighted submenu
            time.sleep(0.8)
        for _ in range(GRUB_SUB_DOWN):
            sock.sendall(b"\x1b[B")  # Down inside the submenu
            time.sleep(0.4)
        if GRUB_LEAF >= 0:
            sock.sendall(b"\r")  # Enter: open the snapshot's kernel menu
            time.sleep(0.8)
            for _ in range(GRUB_LEAF):
                sock.sendall(b"\x1b[B")  # Down to the kernel entry
                time.sleep(0.4)
        # Prompts after this point (second GRUB unlock for a snapshot entry,
        # initramfs encrypt hook) are new output, not the first GRUB prompt.
        luks_base = len(seen)
        sock.sendall(b"\r")  # Enter: boot
        if GRUB_LEAF >= 0:
            print(
                f"GRUB: opened Snapshots, selected entry {GRUB_SUB_DOWN}, opened it"
                f" and selected kernel {GRUB_LEAF} after {GRUB_DOWN} top-level Down presses",
                file=sys.stderr,
            )
        elif GRUB_RIGHT:
            print(
                f"GRUB: opened a submenu and selected entry {GRUB_SUB_DOWN}"
                f" after {GRUB_DOWN} top-level Down presses",
                file=sys.stderr,
            )
        else:
            print(f"GRUB: selected entry {GRUB_DOWN}", file=sys.stderr)

# Encrypted disk: answer the initramfs (and any snapshot cryptomount) passphrase
# prompts, looking only at output produced after the GRUB menu choice.
if LUKS_PASS:
    answered = luks_base
    pass_deadline = time.time() + LOGIN_TIMEOUT
    idle_since = time.time()
    while time.time() < pass_deadline:
        pump()
        chunk = seen[answered:]
        m = re.search(
            rb"(?i)(enter passphrase[^\r\n:]*|passphrase for [^\r\n:]*|enter password[^\r\n:]*)",
            chunk,
        )
        if m:
            time.sleep(0.3)
            send(LUKS_PASS + "\n")
            answered += m.end()
            idle_since = time.time()
            continue
        loading_now = (
            b"Loading initial ramdisk" in seen[luks_base:]
            or b"Loading Initramfs:" in seen[luks_base:]
        )
        if b"login:" in seen[luks_base:]:
            break
        if loading_now:
            # Kernel is starting the initramfs: the next passphrase prompt is
            # Plymouth's graphical one, answered below with monitor keys.
            break
        if time.time() - idle_since > 30:
            break
    kernel_loading = (
        b"Loading initial ramdisk" in seen[luks_base:]
        or b"Loading Initramfs:" in seen[luks_base:]
    )
    if QEMU_MON and kernel_loading:
        # Wait until Plymouth and the encrypt hook are likely to be waiting,
        # then type the passphrase on the graphical console. Retry every few
        # seconds until the serial login prompt appears; keys pressed before
        # the prompt is ready are lost, not buffered by the initramfs.
        ply_deadline = time.time() + LOGIN_TIMEOUT
        sent = 0
        next_send = time.time() + 4
        while time.time() < ply_deadline:
            pump()
            if b"login:" in seen[luks_base:]:
                break
            if time.time() >= next_send:
                type_on_screen(LUKS_PASS)
                sent += 1
                next_send = time.time() + 5
                if sent >= 8:
                    break
            time.sleep(0.2)

# The serial chardev is `server,nowait`: whatever the getty printed while no
# client was connected is gone, and agetty does not reprint "login:" on its own.
# Nudge it with a bare newline every few seconds instead of waiting passively
# (the GUI install test connects long after the live system has booted).
login_deadline = time.time() + LOGIN_TIMEOUT
next_nudge = 0.0
got_login = False
already_shell = False
while time.time() < login_deadline:
    pump()
    if b"login:" in seen:
        got_login = True
        break
    # A previous run may have left its shell open on the console; it is already
    # the account the payload needs, so no login is required.
    if re.search(rb"[$#] ?$", seen.rstrip() + b""):
        already_shell = True
        break
    if time.time() >= next_nudge:
        send("\n")
        next_nudge = time.time() + 5
if not got_login and not already_shell:
    with open(SUMMARY or LOG + ".summary", "w", encoding="utf-8") as fh:
        fh.write("NO LOGIN PROMPT\n\n" + plain(seen)[-4000:])
    raise SystemExit(2)

if not already_shell:
    time.sleep(0.5)
    send(f"{USER}\n")
    if not wait_for([b"Password:"], 60, "password prompt"):
        raise SystemExit(2)
    time.sleep(0.3)
    send(f"{PASSWORD}\n")
    time.sleep(2)
    pump()
send("stty -echo\n")
wait_prompt(20)

# Ship the payload in base64 chunks: one long line would overflow the tty line
# discipline, and a heredoc over a serial link is slow and error prone.
data = base64.b64encode(open(PAYLOAD, "rb").read()).decode()
send(": > /tmp/remote-payload.b64\n")
wait_prompt(20)
for i in range(0, len(data), 700):
    chunk = data[i : i + 700]
    send(f"printf '%s' '{chunk}' >> /tmp/remote-payload.b64\n")
    if not wait_prompt(30):
        print("prompt missing while shipping payload", file=sys.stderr)
pump()

send("base64 -d /tmp/remote-payload.b64 > /tmp/remote-payload.sh && chmod +x /tmp/remote-payload.sh\n")
wait_prompt(60)

send("printf '\\n===BEGIN payload===\\n'\n")
wait_prompt(20)
runner = "sudo -E bash" if USE_SUDO else "bash"
env_prefix = f"env {REMOTE_ENV} " if REMOTE_ENV else ""
send(f"{env_prefix}{runner} /tmp/remote-payload.sh; echo PAYLOAD-EXIT:$?\n")

deadline = time.time() + RUN_TIMEOUT
while time.time() < deadline:
    pump()
    # The echoed command line itself contains `PAYLOAD-EXIT:$?`, so the marker
    # only counts once a real exit status follows it; otherwise a guest whose
    # tty still echoes input ends the run before the payload has printed.
    if re.search(rb"PAYLOAD-EXIT:\d", seen):
        break
else:
    print("payload did not finish in time", file=sys.stderr)

pump()
text = plain(seen)
m = re.search(r"===BEGIN payload===\n(.*?)PAYLOAD-EXIT:(\d+)", text, re.S)
body = m.group(1) if m else text[-20000:]
status = int(m.group(2)) if m else -1

if SUMMARY:
    with open(SUMMARY, "w", encoding="utf-8") as fh:
        fh.write(f"# Serial payload run (exit {status})\n\n```\n{body.strip()}\n```\n")

print(f"payload exit status: {status}", file=sys.stderr)
raise SystemExit(0 if status == 0 else 1)
