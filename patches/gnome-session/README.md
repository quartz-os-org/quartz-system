# GNOME Session on garnet

The reference ISO starts systemd, and its GNOME packages use systemd user
units and logind. The initial garnet patch replaces the GNOME Session
service's readiness notification with `quartz_service_ready`. The garnet
profile must launch that service with `ready notify`. Session phase messages
go to normal process logging for quartz-core to collect.

| Component | Current upstream dependency | quartz integration needed |
| --- | --- | --- |
| GNOME Session | `leader-systemd.c` starts session targets. `gsm-util.c` uses the systemd user manager. `gsm-systemd.c` uses logind. | Start a declared session through quartz-core. Obtain session state and inhibitors through quartz service interfaces. |
| GDM | `pam_systemd` registers sessions. GDM queries logind and the `sd-login` APIs for users, seats, active sessions, and VTs. | Register and end authenticated sessions through quartz-core. Have quartz-core supply their IDs, seat and VT state, and runtime directory. |
| Mutter | `meta-launcher.c` gets session activity and device access through logind. Window and process tracking queries systemd unit and cgroup data. | Supply DRM and input descriptors with acquisition, pause, resume, and release tied to the active session. Resolve app identity through the quartz launcher. |
| GNOME Shell | `loginManager.js` and `endSessionDialog.js` use logind. `shell-util.c` queries the systemd user manager and uses `sd_notify`. | Route power, session controls, app lifecycle, and readiness through quartz-owned APIs and the Shell adapter. |
| Image startup | The live initramfs execs systemd. GNOME startup also expects the system and user D-Bus buses, device discovery, and a per-user runtime directory. | Start the required services from a garnet deployment manifest and test their readiness before starting a graphical session. |

Use the patch controller with a libquartz SDK available to `pkg-config`.
The current GNOME Session build still links libsystemd for the unported
session and login methods. The readiness patch alone cannot boot GNOME
under garnet.

After readiness, the first shared dependency is a session provider in
quartz-core. GDM asks it to register a session after successful PAM
authentication. Quartz-core allocates its ID and runtime directory and
binds it to an authenticated launcher. GNOME Session asks quartz-core to
start and stop the declared service set for that session. Garnet owns the
instances and their cleanup. Mutter's device provider must be able to
pause or revoke access when that session loses its seat. GNOME Shell can
then consume session and power events from the same provider.

The privileged controller can now use `quartz_session_service_start` and
`quartz_session_end` to act on a UID and session over the quartz-core socket.
These operations accept only manifest-defined services and require root
peer credentials. The [GDM patch](../gdm/README.md) now registers authenticated
logins and can start the declared `gnome-session` service. The quartz build
uses a session-bus worker in place of the systemd init worker. It waits for
GNOME Session Manager and returns to GDM when the session ends. The
[first garnet service graph](../../board/garnet/gnome-services.scm) provides entries
for the user bus and session manager. That graph is scoped to one
graphical session per UID and uses the unprivileged test group. A native
image still needs the compositor and desktop services in the graph.

Build `board/garnet/session-bus.c` against libquartz and install it at
`/usr/libexec/quartz/session-bus`. This service uses `/usr/bin/dbus-daemon`
and reports readiness after the daemon publishes its listening address.
Garnet passes the boot-registered session ID, runtime directory, and bus
address to the declared session services.

```sh
python3 patches/patchctl.py prepare gnome-session /path/to/work
python3 patches/patchctl.py build gnome-session /path/to/work
```

The first graphical acceptance test starts a Wayland session on a single
QEMU seat. Verify garnet is PID 1, then verify login, display, keyboard,
mouse, a registered gem launch, logout, and shutdown. Confirm the session
releases its DRM and input access on logout and that quartz-core can read
the boot log. Run this against the quartz providers.

The quartz build excludes the systemd backend, control tool, and unit files.
GNOME Session uses its existing fallback backend until quartz provides
power and session-switching operations. D-Bus activation still works.
The patched Shell calls Initialized when it reaches its compositor
readiness hook. The graphical service graph still needs to launch Shell.
