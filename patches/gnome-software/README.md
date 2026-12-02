# GNOME Software

The [downstream fork](https://github.com/quartz-os-org/gnome-software) tracks
GNOME Software upstream. The preview builds the pinned 51.1 revision with
the patches listed in `series`. GNOME Software supplies the user interface.
The quartz plugin reads GCC's installed state through libquartz and uses
the system gem client for installation and removal. The CLI verifies the
signed catalog and bundle. The preview store offers GCC on demand.

Build in the Fedora GNOME preview SDK with Meson, GCC, GTK4, libadwaita,
AppStream, libxmlb, libsoup 3, json-glib, gsettings-desktop-schemas, and
malcontent development packages. Make the libquartz SDK visible through
`PKG_CONFIG_PATH` and `LD_LIBRARY_PATH` before building and packaging.

```sh
python3 patches/patchctl.py prepare gnome-software /path/to/work
python3 patches/patchctl.py build gnome-software /path/to/work
python3 patches/patchctl.py package gnome-software /path/to/work \
    /path/to/gem /path/to/org.gnome.software.gem
```

The bundle uses the preview base's libc and system-service libraries. The
packaging stage relocates the application plugin directory into the gem and
keeps the plugin and private application dependencies with the payload.
