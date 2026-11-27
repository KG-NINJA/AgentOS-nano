"""Boot the disposable dist/ VM twice and verify core functionality."""
import http.server
import os
from pathlib import Path
import select
import subprocess
import threading
import time
import uuid


class Probe(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"nano-network-ok\n")

    def log_message(self, format, *args):
        pass


def send(vm, data):
    vm.stdin.write(data)
    vm.stdin.flush()


def wait_for(vm, marker):
    # Reply to terminal queries while Codex renders its first screen.
    replies = {
        b"\x1b[6n": b"\x1b[1;1R",
        b"\x1b]10;?\x1b\\": b"\x1b]10;rgb:ffff/ffff/ffff\x1b\\",
        b"\x1b]11;?\x1b\\": b"\x1b]11;rgb:0000/0000/0000\x1b\\",
    }
    deadline = time.monotonic() + 75
    received = b""
    while True:
        remaining = deadline - time.monotonic()
        if remaining <= 0 or not select.select([vm.stdout], [], [], remaining)[0]:
            break
        chunk = os.read(vm.stdout.fileno(), 4096)
        if not chunk:
            break
        received += chunk
        for query in tuple(replies):
            if query in received:
                send(vm, replies.pop(query))
        if marker in received.replace(b"\r\n", b"\n"):
            return
    raise RuntimeError(received.decode(errors="replace"))


def boot(checks, check_tui=False):
    root = Path(__file__).resolve().parents[1]
    with subprocess.Popen(
        ["bash", str(root / "run.sh")],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
    ) as vm:
        try:
            wait_for(vm, b"agentos-nano:~/workspace$ ")
            # The success token is split so serial input echo cannot satisfy the check.
            send(vm, (checks + " && printf '\\n%s%s\\n' NANO_ OK\n").encode())
            wait_for(vm, b"\nNANO_OK\n")
            if check_tui:
                send(vm, b"codex -c check_for_update_on_startup=false\n")
                wait_for(vm, b"Sign in with ChatGPT")
                # Onboarding discards input queued during its first paint.
                time.sleep(1)
                send(vm, b"\x03")
                wait_for(vm, b"agentos-nano:~/workspace$ ")
            send(vm, b"exit\n")
            if vm.wait(timeout=30) != 0:
                raise RuntimeError("QEMU exited unsuccessfully")
        finally:
            if vm.poll() is None:
                vm.kill()


def main():
    marker = f".nano-smoke-{uuid.uuid4().hex}"
    with http.server.HTTPServer(("127.0.0.1", 0), Probe) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            port = server.server_port
            boot(
                'test "$(id -u)" = 1000'
                ' && test "$PWD" = /home/codex/workspace'
                ' && test -t 0'
                ' && codex --version | grep -q "^codex-cli "'
                ' && codex login --help | grep -q -- --device-auth'
                ' && git --version && rg --version'
                ' && grep -q "^nameserver " /etc/resolv.conf'
                f' && test "$(wget -qO- http://10.0.2.2:{port}/)" = nano-network-ok'
                " && codex sandbox -c 'sandbox_mode=\"read-only\"' -- /bin/sh -c"
                ' \'command -v touch && ! touch "$HOME/workspace/.nano-sandbox-write"\''
                " && codex sandbox -c 'sandbox_mode=\"workspace-write\"' -- /bin/sh -c"
                f" 'printf persisted > {marker}'",
                check_tui=True,
            )
            boot(f'test "$(cat {marker})" = persisted && rm {marker}')
        finally:
            server.shutdown()
    print("AgentOS-nano passed boot, Codex sign-in screen, sandbox, network and persistence checks.")


if __name__ == "__main__":
    main()
