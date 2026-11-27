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
        if marker in received.replace(b"\r\n", b"\n"):
            return
    raise RuntimeError(received.decode(errors="replace"))


def boot(checks):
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
                ' && ! command -v codex'
                ' && [[ "$PATH" == "$HOME/.local/bin:"* ]]'
                ' && git --version && curl --version && bwrap --version'
                ' && grep -q "^nameserver " /etc/resolv.conf'
                f' && test "$(curl -fsS http://10.0.2.2:{port}/)" = nano-network-ok'
                ' && bwrap --unshare-user --unshare-pid --unshare-net'
                ' --ro-bind / / --dev /dev --proc /proc -- /bin/sh -c'
                f" '! touch {marker}'"
                ' && bwrap --unshare-user --unshare-pid --unshare-net'
                ' --ro-bind / / --dev /dev --proc /proc --bind "$PWD" "$PWD"'
                ' --chdir "$PWD" -- /bin/sh -c'
                f" 'printf persisted > {marker}'"
            )
            boot(f'test "$(cat {marker})" = persisted && rm {marker}')
        finally:
            server.shutdown()
    print("AgentOS-nano passed boot, dependency, sandbox, network and persistence checks.")


if __name__ == "__main__":
    main()
