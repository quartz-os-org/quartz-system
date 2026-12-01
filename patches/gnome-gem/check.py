"""Verify that the GNOME adapter publishes and removes a visible GIO app."""

import ctypes
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

gem, adapter, bundle = [Path(arg).resolve() for arg in sys.argv[1:]]
inspection = subprocess.check_output([gem, "inspect", bundle], text=True)
app_id = next(line[4:] for line in inspection.splitlines() if line.startswith("id: "))
desktop_id = f"quartz-gem-{app_id}.desktop"


def wait_for(path, present):
    deadline = time.monotonic() + 8
    while path.exists() != present:
        if time.monotonic() >= deadline:
            raise AssertionError(f"{path} did not reach expected presence {present}")
        time.sleep(0.05)


with tempfile.TemporaryDirectory() as temporary:
    home = Path(temporary)
    environment = dict(os.environ, HOME=temporary, XDG_DATA_HOME=str(home / "data"),
                       XDG_STATE_HOME=str(home / "state"), XDG_CURRENT_DESKTOP="GNOME")
    entry = home / "data/applications" / desktop_id
    applications = home / "Applications"
    subprocess.run([gem, "rescan"], check=True, env=environment)
    assert not entry.exists()

    # GIO is the consumer used by the GNOME app grid and Settings › Apps.
    os.environ.update(environment)
    gio = ctypes.CDLL("libgio-2.0.so.0")
    gio.g_desktop_app_info_new.argtypes = [ctypes.c_char_p]
    gio.g_desktop_app_info_new.restype = ctypes.c_void_p
    gio.g_app_info_should_show.argtypes = [ctypes.c_void_p]
    gio.g_app_info_should_show.restype = ctypes.c_int

    watcher = subprocess.Popen([adapter, "--watch"], env=environment)
    try:
        installed = applications / "Dropped.gem"
        shutil.copyfile(bundle, installed)
        subprocess.run([gem, "rescan"], check=True, env=environment)
        wait_for(entry, True)
        record = gio.g_desktop_app_info_new(desktop_id.encode())
        assert record and gio.g_app_info_should_show(record)
        assert "X-Quartz-Gem-ID=" + app_id in entry.read_text()
        installed.unlink()
        subprocess.run([gem, "rescan"], check=True, env=environment)
        wait_for(entry, False)
    finally:
        watcher.terminate()
        watcher.wait(timeout=5)

print("GNOME registry adapter visibility and removal passed")
