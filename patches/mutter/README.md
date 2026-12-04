# Mutter seat provider

The patch series builds upstream Mutter with a seatd provider for DRM and
input device access. The stock launcher remains available in builds that
leave the quartz-seat option off. The quartz profile requires
LIBSEAT_BACKEND=seatd and an active seat. It fails startup if either is
missing.

A development image must start seatd before the compositor. Restrict its
socket to the graphical session launcher. The socket grants control of
graphics and input devices and must stay outside gem sandboxes.

This profile assumes one active graphical seat. Losing the seat or the
broker terminates Mutter and closes its device descriptors. A profile
that keeps the session alive across VT switches needs to pause input and
rendering, acknowledge seat loss, and reopen its devices on resume.

GDM greeter and seat discovery, the PAM session stack, and GNOME Shell's
own logind calls are outside the compositor's device provider.
