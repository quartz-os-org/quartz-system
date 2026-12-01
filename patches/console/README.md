# Console compatibility

This recipe is pinned to Console 48.0.1. The patch uses libquartz for the
configured shell, monospace font, and proxy settings. Console retains its own
preferences schema. An explicit command runs as an executable with arguments.
To run a shell command string, supply an interpreter explicitly after `--`.

VTE uses its standalone PTY spawning path. The private VTE build disables
systemd scope registration. The private AppStream build provides metadata
handling with its optional device backend disabled. These choices are local
to the Console recipe. Staging rejects `libsystemd` and `libudev` if they
appear in the ELF dependency closure.

Build with the [patch system](../README.md) in a Linux SDK that provides
Meson, a C and C++ toolchain, the GTK development dependencies, and libquartz.
The gem carries the application, its own schema, and its private ELF
libraries. The reference smoke test uses Debian libc, the loader, and a
separate libquartz from the host side, along with a Wayland compositor and
session D-Bus. On an extracted bundle, the test harness sets the private
library search path and the app schema directory before invoking `usr/bin/kgx`.
Quartz's managed launcher will provide those paths.

From a Linux Wayland session, run the test against a built bundle.

```sh
dbus-run-session -- sh patches/console/smoke.sh /path/to/console.gem /path/to/libquartz/build
```

The test checks the library split, launches Console, waits for the compositor
to configure its window, and verifies the running shell against the account
provider. It deliberately sets an incorrect SHELL environment variable.
