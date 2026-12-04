# GNOME gem adapter

This adapter owns the file association, the GTK launch prompt, and the
desktop records used by the GNOME app grid and Settings Apps. It enumerates
and watches the per-user registry through libquartz. The core gem manager
handles discovery and registration from Applications and has no GNOME
dependency.

The app grid and Files use the artwork staged under
`/usr/share/quartz/gem-icons/`. The registry adapter sets the menu's desktop
entry icon. The Files adapter sets the local file's GVfs custom icon and
preserves any existing custom icon. Gems without staged artwork use the
desktop's generic icon.

Build libquartz beside quartz-system, then stage the adapter from the
quartz-system root.

```sh
python3 patches/patchctl.py stage-adapter gnome-gem /path/to/image-root
```

Build the shared MIME cache after staging and configure
`quartz-gem.desktop` as the default for `application/x-quartz-gem`.
The GNOME session autostart activates the registry watcher and its GNOME
projection. Keep the normal GNOME app filtering and parental controls.

For a local discovery test, pass the gem CLI, staged adapter executable,
and a fixture gem to `python3 patches/gnome-gem/check.py` with the libquartz
build directory on the loader path.
