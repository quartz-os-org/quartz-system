# GDM session registration

The patched GDM 51.1.1 worker registers a session through libquartz after
PAM opens it and asks quartz-core to end it during PAM teardown. It exports
`QUARTZ_SESSION_ID` and the core-verified `XDG_RUNTIME_DIR` for the launched
session. The runtime directory is private to the UID and lasts for this boot.
This ID identifies the session
and carries no authority to start or stop services on its own. The system
checks kernel peer credentials at the service socket.

With the quartz launcher option enabled, the worker starts the named
`gnome-session` service after opening PAM and configuring the environment.
The deployment must supply that session-scoped service and its session
bus dependency. A failure to start the declared service aborts the login
and runs the existing session cleanup.

Garnet keeps the issued IDs for the lifetime of the boot. Quartz-core
checks the UID and ID before starting session services or asking garnet
to stop them. An ended ID cannot start new services.

This patch leaves GDM's existing VT, seat, and logind integration in place
while the quartz providers for those operations are under development.
See the [GNOME Session integration notes](../gnome-session/README.md)
for the graphical boot acceptance test.
