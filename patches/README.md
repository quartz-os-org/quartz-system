# quartz patch system

This directory is the source of truth for the patch series shipped in official
images. Each component with quartz changes gets its own subdirectory, such as
`gnome-shell/`, `mutter/`, `gdm/`, or `gnome-session/`. Add the following
files together when the first patch for that component is ready.

- `upstream` records the original repository URL and the full upstream commit
  used for the build.
- `series` lists the patch filenames in application order, one per line.
- Numbered `.patch` files contain the actual changes, generated with
  `git format-patch`. Their commit messages explain the upstream dependency
  being replaced.
- `meson.options` holds reviewed build options for the component.
- `deps/<name>/` repeats the upstream, series, and option files for a private
  library built before the application.
- Applications that produce a gem also have `gem.scm` and a `stage.sh`
  install recipe. The recipe chooses the private libraries and declares
  the interfaces provided by the deployment.

```sh
python3 patches/patchctl.py plan console
python3 patches/patchctl.py prepare console /path/to/fresh-work
python3 patches/patchctl.py verify console /path/to/fresh-work
python3 patches/patchctl.py build console /path/to/fresh-work
python3 patches/patchctl.py package console /path/to/fresh-work /path/to/gem /path/to/console.gem
```

Use a build environment with the component's compiler and development
dependencies. The first builder targets Meson on x86-64 Linux. Prepare
fetches exact commits into separate checkouts, applies the series, and records
source hashes. Pass `--source NAME=/path/to/git-checkout` to reuse an existing
source while retaining the pin. Verify checks the patch digests, build
options, revisions, and checkout cleanliness. Build installs private
dependencies into the work directory. Package hands the staged app to
`gem build`.

Keep the tracking branch in each fork synchronized with its original upstream.
Build the quartz integration branch from the recorded upstream commit and the
matching patch series. Review the patches here alongside the image changes.
When updating, reapply the series to the candidate upstream revision, update
the patch files and pin together, then run the reference VM checks before
using the new revision in an official image.

Application compatibility belongs here. Translate used behavior to the
published quartz APIs, and select an upstream build option when a dependency
has an appropriate standalone mode. Keep app-specific translations and
libraries scoped to that app. The [Console recipe](console/README.md) is the
first integration. GNOME session and init integration is separate work.

Stage the [GNOME gem adapter](gnome-gem/README.md) with
`python3 patches/patchctl.py stage-adapter gnome-gem DESTDIR`.
The [Settings recipe](gnome-control-center/README.md) applies its separate
source patch with parental controls enabled.

## Files, Settings, and Parental Controls

The `nautilus`, `gnome-control-center`, and `malcontent` recipes pin
the application sources and define their gem identities. Their shared
staging script rejects unresolved libraries and any dependency on
libsystemd or libudev. Privileged service and policy files belong to the
base deployment.

The Fedora preview resolves those libraries through these dependencies:

| App | Dependencies to address in the patch stack |
| --- | --- |
| Files | `libgnome-desktop-4` uses libsystemd and libudev. |
| Settings | `libaccountsservice` uses libsystemd, and `libgnome-desktop-4` uses libudev and libsystemd. |
| Parental Controls | `libpolkit-gobject-1` uses libsystemd, and `libcolord` uses libudev. |

Use the upstream gnome-desktop build options for optional providers
where possible. The Files recipe pins a private gnome-desktop build that
disables its optional systemd and udev providers while keeping the
thumbnailer library. With that build in the loader path, Files still
reaches libsystemd through GIO's `libmount` and libudev through GTK's
`libcolord`. The private GLib and GTK builds disable those optional
features. GIO retains its built-in mount-table support. This is scoped
to Files. The Settings and Parental Controls builds must preserve
session checks and the existing malcontent policy and authorization
behavior. Enable each gem in the default plan after testing that its
desktop entry and privileged actions work through the quartz integration.
