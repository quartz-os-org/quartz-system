# Files

This recipe builds Nautilus 51.1 with three private dependencies.

- GNOME Desktop keeps its thumbnail library and disables its optional
  systemd, udev, and QR providers.
- GLib builds GIO without libmount. GIO uses its built-in mount reader.
- GTK builds without colord and its optional GStreamer backend. Files
  delegates media playback to other apps and keeps its thumbnail support.
- The preview bundle omits the optional removable-media software autorun
  helper. The ordinary file browser and its properties plugins are staged.

The Fedora preview SDK needs the build dependencies of `nautilus`,
`gnome-desktop3`, `glib2`, and `gtk4`, plus Git, SassC, and the gem build
tools. Use `patchctl.py prepare`, `build`, and `package`. Meson fetches
the revisions pinned by upstream wrap files when needed.

The packaging check rejects unresolved libraries, libsystemd, and libudev
in the installed Files executables and extensions. `sh smoke.sh FILES.gem`
checks the packaged dependencies and the presence of the entry point.
The preview bundle opened a local directory as an unprivileged user in
an isolated graphical session. The GNOME desktop test still needs the
gem MIME handler, mounted-volume browsing, and removal of the native
Files package.
