#!/usr/bin/env python3
"""Unprivileged, local screenshot/keyboard viewer for SafeStart-Test."""
import json
import queue
import subprocess
import threading
import tkinter as tk

BROKER = "/usr/local/libexec/safestart-test-console-broker"
MAX_RESPONSE = 12 * 1024 * 1024
ROWS = ((0x02, "1234567890-="), (0x10, "qwertyuiop[]"),
        (0x1e, "asdfghjkl;'"), (0x2c, "zxcvbnm,./"))
KEYS = {ch: (start + i, False) for start, row in ROWS for i, ch in enumerate(row)}
KEYS.update({"\x60": (0x29, False), "\\": (0x2b, False), " ": (0x39, False)})
KEYS.update({k: (v, False) for k, v in
             {"Escape": 1, "BackSpace": 14, "Tab": 15, "Return": 28}.items()})
KEYS.update({f"F{i}": (0x3a + i, False) for i in range(1, 11)})
# F11/F12 are separately supported by the broker.
KEYS.update({"F11": (0x57, False), "F12": (0x58, False)})
KEYS.update({k: (v, True) for k, v in
             {"Home": 0x47, "Up": 0x48, "Prior": 0x49, "Left": 0x4b,
              "Right": 0x4d, "End": 0x4f, "Down": 0x50, "Next": 0x51,
              "Insert": 0x52, "Delete": 0x53, "KP_Enter": 0x1c}.items()})
SHIFTED = dict(zip("!@#$%^&*()_+{}:\"<>?~|", "1234567890-=[];',./\x60\\"))
PUNCT = {"minus": "-", "equal": "=", "bracketleft": "[", "bracketright": "]",
         "semicolon": ";", "apostrophe": "'", "comma": ",", "period": ".",
         "slash": "/", "grave": "\x60", "backslash": "\\", "space": " ",
         "exclam": "!", "at": "@", "numbersign": "#", "dollar": "$", "percent": "%",
         "asciicircum": "^", "ampersand": "&", "asterisk": "*", "parenleft": "(",
         "parenright": ")", "underscore": "_", "plus": "+", "braceleft": "{",
         "braceright": "}", "colon": ":", "quotedbl": '"', "less": "<",
         "greater": ">", "question": "?", "asciitilde": "~", "bar": "|"}


def key_request(keysym, state):
    shift = bool(state & 1)
    ctrl = bool(state & 4)
    alt = bool(state & 8)
    # Caps/Num Lock, Super, AltGr and arbitrary Unicode are not implemented.
    symbol = PUNCT.get(keysym, keysym)
    if symbol in SHIFTED:
        shift = True
        symbol = SHIFTED[symbol]
    if len(symbol) == 1 and symbol.isascii() and symbol.isupper():
        shift = True
        symbol = symbol.lower()
    if symbol not in KEYS:
        return None
    code, ext = KEYS[symbol]
    return {"op": "key", "code": code, "extended": ext, "shift": shift,
            "ctrl": ctrl, "alt": alt}


def worker(requests, responses, stop):
    process = None
    try:
        process = subprocess.Popen(["/usr/bin/sudo", "-n", "-H", "-u", "safestart", BROKER],
                                   stdin=subprocess.PIPE, stdout=subprocess.PIPE)
        while not stop.is_set():
            try:
                request = requests.get(timeout=0.15)
            except queue.Empty:
                request = {"op": "screen"}
            process.stdin.write(json.dumps(request).encode() + b"\n")
            process.stdin.flush()
            line = process.stdout.readline(MAX_RESPONSE + 1)
            if not line or len(line) > MAX_RESPONSE or not line.endswith(b"\n"):
                raise ValueError("Console broker stopped or returned an invalid response")
            response = json.loads(line)
            if "error" in response:
                raise ValueError(response["error"])
            if "png" in response:
                responses.put(("screen", response["png"]))
                stop.wait(0.35)
    except (OSError, ValueError) as exc:
        responses.put(("error", str(exc)))
    finally:
        if process is not None:
            process.stdin.close()
            try:
                process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                process.terminate()


def main():
    root = tk.Tk()
    root.title("SafeStart-Test — experimental restricted console")
    status = tk.StringVar(value="Connecting; US keyboard layout; no secrets")
    display = tk.Label(root, bg="black", takefocus=True)
    display.pack(fill="both", expand=True)
    tk.Label(root, textvariable=status).pack(fill="x")
    requests = queue.Queue(maxsize=32)
    responses = queue.Queue()
    stop = threading.Event()
    thread = threading.Thread(target=worker, args=(requests, responses, stop), daemon=True)

    def key(event):
        request = key_request(event.keysym, event.state)
        if request and not stop.is_set():
            try:
                requests.put_nowait(request)
            except queue.Full:
                status.set("Input queue full — key not sent")
        return "break"

    def refresh():
        latest = None
        while True:
            try:
                kind, data = responses.get_nowait()
            except queue.Empty:
                break
            if kind == "error":
                status.set("Disconnected: " + data)
                stop.set()
            else:
                latest = data
        if latest is not None:
            try:
                image = tk.PhotoImage(data=latest, format="png")
                display.configure(image=image)
                display.image = image
                if not stop.is_set():
                    status.set("Connected — click display for keyboard focus; no secrets")
            except tk.TclError as exc:
                status.set("Invalid display: " + str(exc))
                stop.set()
        root.after(80, refresh)

    def close():
        stop.set()
        root.destroy()

    display.bind("<Button-1>", lambda event: display.focus_set())
    display.bind("<KeyPress>", key)
    root.protocol("WM_DELETE_WINDOW", close)
    display.focus_set()
    thread.start()
    refresh()
    root.mainloop()


if __name__ == "__main__":
    main()
