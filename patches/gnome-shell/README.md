# GNOME Shell on garnet

The quartz build routes compositor readiness through libquartz. It passes
application stdout and stderr through to the supervisor and leaves
application launch scope management to quartz. It builds without Shell's
direct libsystemd dependency and skips the upstream systemd user units.

The quartz build selects a dedicated login provider and excludes the
login1 interface XML. GDM registration still uses GDM's own D-Bus API.
This single-seat development provider has no session enumeration, lock
or reauthentication support, or power integration. Those operations
need quartz providers before using this build as the reference desktop.

The supervised Shell asks GNOME Session to enter its running phase
before reporting readiness to garnet. The graphical service graph still
needs to launch Shell and the remaining desktop services.
