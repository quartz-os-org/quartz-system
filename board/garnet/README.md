# garnet live boot

Pass `--garnet` to `build-gnome-iso.sh` with a prepared GNOME release
for garnet. Its root filesystem must contain `/usr/sbin/garnet`,
`/usr/libexec/quartz-core`, and a compiled `/etc/quartz/services.tsv`.
The current Fedora preview is a separate profile.

The builder audits the assembled root before packaging. It rejects
systemd components and known systemd references in ELF files, including
optional references. Run the same check against a staged root with
`python3 board/garnet/audit-garnet-root.py ROOT`. The scan catches known
references. A successful scan also needs runtime verification in QEMU.

The garnet initramfs mounts cgroup v2 and passes control to garnet at
PID 1 with the supplied quartz-core and manifest paths. The handoff
has booted a minimal QEMU guest. That guest verified PID 1 and the
cgroup mount from a service launched by garnet.

Before calling the GNOME image ready, boot it with a visible display.
Verify the greeter, password login, keyboard and mouse, a registered
gem launch, logout, and shutdown. Verify the guest PID 1 and the
absence of systemd processes and services during the same run.

The patch system has pinned `dbus` and `seatd` recipes for this profile.
Install the rebuilt D-Bus daemon and configuration with a
`messagebus` service account. Install `session-bus.c` as
`/usr/libexec/quartz/session-bus` after building it against libquartz. The garnet ISO builder installs the `session-env` adapter, which sets
desktop environment variables for session services. Garnet passes only
the opaque process scope. The GNOME manifest starts the native system
bus and passes session bus startup
through the same helper. The system bus was tested in an isolated
container for readiness and the process credentials GDM needs.

## Demo apps

Every GNOME live demo includes all applications listed in
`board/gnome/core-gems.tsv`. The ISO builder validates the payloads. The
desktop wrapper seeds the user once and projects registered gems into
the GNOME app grid before starting the session. GCC stays available
from vein.
