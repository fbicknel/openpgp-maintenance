#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
bash bundle-copy.sh | sed '$d' > "$tmp/lib"
cd "$tmp"
mkdir bin
for tool in cat awk grep sleep; do ln -s "$(command -v "$tool")" "bin/$tool"; done
cat > driver <<'DRIVER'
source lib
PATH=$PWD/bin
if command -v stty; then exit 1; fi
profile 1
src=$serial
lsblk() {
    local state
    state=$(cat state)
    if [[ $1 == -nrpo ]]; then
        echo /dev/sdz1
        if [[ $state == ready ]]; then echo /dev/sdz2; fi
    else
        case $state in
            source) echo "/dev/sdz $src" ;;
            neither) echo "/dev/sdx unrelated" ;;
            both) echo "/dev/sdy $src"; echo "/dev/sdz $serial" ;;
            duplicate) echo "/dev/sdy $serial"; echo "/dev/sdz $serial" ;;
            *) echo "/dev/sdz $serial" ;;
        esac
    fi
    echo "$state" >> polls
}
blkid() {
    [[ $(cat state) != probing ]] || return 2
    [[ $* == *"UUID=$public"* ]] || exit 1
    echo /dev/sdz1
}
sleep() { command sleep .04; }
trap 'exit 130' INT
wait_for_drive_two
echo NEXT
read -r answer
[[ $answer == expected ]]
DRIVER
# Operate a real pseudo-terminal without any media or keys.
python3 - <<'PY'
import os, pathlib, pty, select, signal, termios, time
state = pathlib.Path("state")
polls = pathlib.Path("polls")
for case in ("ready", "cancel", "duplicate"):
    state.write_text("source")
    polls.write_text("")
    pid, fd = pty.fork()
    if not pid:
        os.execlp("bash", "bash", "driver")
    output = bytearray()
    def update():
        if select.select([fd], [], [], .02)[0]:
            try:
                output.extend(os.read(fd, 4096))
            except OSError:
                pass
    def until(predicate):
        deadline = time.monotonic() + 5
        while not predicate():
            assert time.monotonic() < deadline, output
            update()
    def change(name):
        pathlib.Path("new").write_text(name)
        os.replace("new", state)
    try:
        until(lambda: b"Ctrl+C" in output)
        assert b"\x1b[7m" in output and b"\x1b[0m" in output
        os.write(fd, b"accidental-input\npartial")
        for phase in ("source", "neither", "both", "probing", "partition"):
            change(phase)
            until(lambda: polls.read_text().splitlines().count(phase) >= 3)
            assert b"NEXT" not in output
        if case == "cancel":
            os.write(fd, b"\x03")
        else:
            change(case)
        if case == "ready":
            until(lambda: b"NEXT" in output)
            os.write(fd, b"expected\n")
        until(lambda: os.waitid(os.P_PID, pid, os.WEXITED | os.WNOHANG | os.WNOWAIT))
        _, status = os.waitpid(pid, 0)
        pid = None
        assert os.waitstatus_to_exitcode(status) == dict(ready=0, cancel=130, duplicate=1)[case], (status, output)
        flags = termios.tcgetattr(fd)[3]
        assert flags & termios.ECHO and flags & termios.ICANON
        assert b"accidental-input" not in output
        if case != "ready":
            assert b"NEXT" not in output
    finally:
        if pid:
            os.killpg(pid, signal.SIGKILL)
            os.waitpid(pid, 0)
        os.close(fd)
print("Automatic detection, silent input discard, Ctrl+C and terminal restoration passed")
PY
