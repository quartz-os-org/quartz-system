# GNOME Logs on quartz

The quartz build keeps the GNOME Logs desktop identity and uses libquartz
to read current and previous boot logs. It replaces the journal-dependent
view with a read-only boot-log view, a boot selector, and reload. The
quartz API supplies text records, so this view does not synthesize
journal timestamps, categories, or fields.

Quartz-core currently grants raw boot log access only to root. The app
shows an authorization message to a regular desktop user. Desktop
authorization remains a separate quartz-core and corundum integration
task.

Build the pinned patch series with libquartz available to pkg-config.
In the preview SDK, stage the resulting binary alongside the existing
GNOME Logs app assets, then pack it with the normal gem CLI.

```sh
python3 patches/patchctl.py prepare gnome-logs /path/to/work
python3 patches/patchctl.py build gnome-logs /path/to/work
board/gnome/stage-preview-app.sh gnome-logs /path/to/payload \
    /path/to/work/build/gnome-logs/src/gnome-logs
gem pack /path/to/payload org.gnome.logs.gem
```
