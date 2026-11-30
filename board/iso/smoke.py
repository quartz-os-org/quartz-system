"""Boot a Quartz ISO and verify its userspace through the serial console."""

import argparse
import os
import selectors
import subprocess
import sys
import tempfile
import time
from pathlib import Path


def smoke_test(iso, firmware):
    with tempfile.TemporaryDirectory() as workspace:
        args = [
            "qemu-system-x86_64", "-machine", "pc,accel=tcg", "-m", "1024",
            "-cdrom", str(iso.resolve()), "-boot", "d", "-display", "none",
            "-monitor", "none", "-serial", "stdio", "-nic", "none", "-no-reboot",
        ]
        if firmware:
            code, template = firmware
            variables = Path(workspace) / "vars.fd"
            variables.write_bytes(template.read_bytes())
            args += [
                "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
                "-drive", f"if=pflash,format=raw,file={variables}",
            ]

        with subprocess.Popen(args, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT) as guest, selectors.DefaultSelector() as selector:
            selector.register(guest.stdout, selectors.EVENT_READ)
            deadline = time.monotonic() + 180
            buffered = b""

            def expect(marker):
                nonlocal buffered
                while marker not in buffered:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0 or not selector.select(remaining):
                        raise RuntimeError(f"Timed out waiting for {marker!r}")
                    chunk = os.read(guest.stdout.fileno(), 4096)
                    if not chunk:
                        raise RuntimeError(f"QEMU exited before {marker!r}")
                    sys.stdout.buffer.write(chunk)
                    sys.stdout.buffer.flush()
                    buffered = (buffered + chunk)[-65536:]
                buffered = buffered.split(marker, 1)[1]

            try:
                expect(b"quartz login:")
                guest.stdin.write(b"root\n")
                guest.stdin.flush()
                expect(b"# ")
                guest.stdin.write(
                    b"grep -qx ID=quartz /etc/os-release && "
                    b'test "$(uname -m)" = x86_64 && '
                    b"printf '\\n%s%s\\n' QUARTZ_ BOOT_OK\n"
                )
                guest.stdin.flush()
                expect(b"\nQUARTZ_BOOT_OK\r\n")
            finally:
                if guest.poll() is None:
                    guest.kill()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("iso", type=Path)
    parser.add_argument("--uefi", nargs=2, type=Path, metavar=("CODE", "VARS"))
    options = parser.parse_args()
    smoke_test(options.iso, options.uefi)
