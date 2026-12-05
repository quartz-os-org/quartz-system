# Quartz reference system

Quartz is a Linux-based OS with a stable userspace contract. The first target
is an x86-64 development VM with a serial console and Weston's minimal
Wayland desktop shell. Buildroot assembles the kernel and initial filesystem,
including BusyBox and Weston. Quartz will define and test the
application ABI as its own userspace takes shape.

## Atomic base

The desktop environment, init, libc, and the services behind the public
userspace ABI ship together in one base snapshot. The running snapshot is
read-only. A custom Quartz update manager will verify and stage a complete
release alongside the running one, then select it for the next boot once it
is fully staged. The previous snapshot stays bootable for rollback. Writable
state, including user files, installed Gems, and app data, lives outside
the base snapshots.

Each base release must preserve the documented behavior of its supported
userspace interfaces. Release tests run binaries built against earlier
versions of those interfaces on the new snapshot. A node can ship a different
desktop shell in its base while honoring the same shared application
interfaces.

## Scheme deployment

A trusted `system.scm` describes a machine's deployment. The intended scope
is the whole system, including the hardware target, init, libc, desktop,
enabled services, and storage layout. The deployer will turn that declaration
into a release that the Quartz updater can stage and activate. The same
declaration should work for a fresh install and for changing an existing
machine. Pinning the release inputs will let a saved declaration select the
same inputs again later.

The reference VM uses `system.scm` to select its complete base build
configuration. Component choices currently live in that configuration.
Per-component Scheme declarations and on-device activation are still to be
implemented. The deployment file builds the base independently of Gem files.

## Gems

A Gem is an AppImage-style application bundle distributed as one `.gem` file.
Every Gem contains a Lisp config for the app alongside its executables and any
private dependencies. Users can keep the file and install it offline or obtain
the same file through a repository. Guix inspires the Lisp used to describe
apps and system configuration. Gems are for apps that run on top of the
userspace, such as a calculator or a game. The base update manager has no
dependency on the Gem format or installer. Gem installation leaves the base
snapshot intact.

## Build and boot

Use a Linux build host with Guile, the Buildroot prerequisites, and QEMU with
graphical display support installed.
Keep both source trees and the output on a Linux filesystem when using WSL.
From this directory, pass the path to an extracted Buildroot 2026.02 tree.

```sh
guile deploy.scm /path/to/buildroot-2026.02 system.scm
sh boot.sh
```

On Debian under WSL 2, install `qemu-system-gui` for the window through
WSLg. Windows PATH entries can contain spaces that Buildroot rejects. Run
the deployment command with a Linux-only PATH in that case.

```sh
env PATH=/usr/local/bin:/usr/bin:/bin guile deploy.scm /path/to/buildroot-2026.02 system.scm
```

At the serial login prompt, enter `root`. This local development image uses
a blank root password and QEMU user networking without host port forwarding.
Run `hostname`, `cat /etc/os-release`, and `uname -m` to check for
`quartz`, `ID=quartz`, and `x86_64`. Check `mount` for a read-only root and
try `touch /etc/quartz-write-test`, which should fail with a read-only
filesystem error. To open the desktop in the QEMU window, run
`sh /etc/quartz/start-desktop.sh` from the serial console. Click the terminal
icon on the Weston panel to check keyboard and mouse input. Weston uses
software rendering in this development VM. Press Ctrl+C at the serial console
to stop Weston, then run `poweroff` to shut down.

The ext2 VM uses a single read-only image. The separate Btrfs VM below
exercises update and rollback.

## Btrfs deployment VM

Build two local release artifacts from the Scheme declarations.

```sh
guile deploy.scm /path/to/buildroot-2026.02 releases/a.scm
guile deploy.scm /path/to/buildroot-2026.02 releases/b.scm
```

Each artifact under `out/releases/` contains `kernel`, `rootfs.tar`,
`release`, and `SHA256SUMS`. Stage and boot those artifacts with the
[Quartz deployment manager](https://github.com/quartz-os-org/quartz-deploy).

## Live ISO

Build the x86-64 preview on Linux from an extracted Buildroot 2026.02 tree.
Install fakeroot, cpio, xorriso, mtools, grub-common, grub-pc-bin and
grub-efi-amd64-bin for image assembly.

```sh
guile deploy.scm /path/to/buildroot-2026.02 system.scm
bash build-iso.sh out/images out/quartz-x86_64.iso
iso=out/quartz-x86_64.iso
python3 board/iso/smoke.py "$iso"
python3 board/iso/smoke.py "$iso" --uefi /usr/share/OVMF/OVMF_CODE_4M.fd /usr/share/OVMF/OVMF_VARS_4M.fd
qemu-system-x86_64 -m 1024 -cdrom "$iso" -boot d -serial stdio \
    -vga none -device virtio-vga -device virtio-tablet-pci -nic none
```

The ISO boots a live session in RAM. Log in as `root` with no password and
start Weston with `sh /etc/quartz/start-desktop.sh`. QEMU runs with networking
disabled in the example. Treat this image as a VM preview. Secure Boot,
installation, and persistence are outside the scope of this ISO.

GitHub Actions builds from the checked-out revision and a checksum-pinned
Buildroot archive. It uploads the ISO, SHA-256 checksum, and build information
after both firmware boot checks pass. Pushing a `preview-*` tag runs the same
checks before publishing a GitHub prerelease.

## Offline app provisioning for the GNOME preview

The x86-64 GNOME live demo uses a separate ISO build. It starts GNOME directly
and keeps session writes in RAM. The [live demo build notes](board/gnome/README.md#live-demo-iso)
describe the preinstalled gems, Scheme shell, and vein test.

`deploy-gnome.scm` accepts a Linux-built gem CLI followed by one or more
trusted `.gem` files after its existing password-file argument. The
assembler validates the bundles and includes them in the release image.
The preview home service installs them as the user through the normal
registration path before the login screen. It writes a receipt in the
user's persistent home after all installs succeed, so later boots do
not reinstall apps the user has removed.

This is the preload input to the installer work. The existing
`build-iso.sh` still builds the separate Buildroot live preview. The GNOME
release artifact continues to use the QEMU deployment path.

To include the Scheme CLI and gem client, stage both repositories with
`make install PREFIX=/usr DESTDIR=/absolute/path/to/stage` and pass that
directory as `QUARTZ_CLI_STAGE` when assembling the GNOME image. This
installs `quartz`, `gem`, `gem-remote`, and the official vein public key.

The [core app list](board/gnome/core-gems.tsv) names the gem IDs and their
upstream desktop IDs. The complete app set is staged with
`board/gnome/fetch-core-gems.py`. Pass a two-column file containing each
gem ID and its exact released version, the repository URL, its trusted
public key, and the gem tools. The command only publishes the staging
directory after every download verifies. Pass the resulting `.gem` files
to the GNOME assembler for offline registration.

Console 48.0.1 is available on the official vein remote. The preview uses
the same bundle for online installation and offline seeding. Files and
Settings still use the image's native packages. In the preview, their
ELF dependency chains reach systemd and udev through
`libgnome-desktop-4`; Settings also reaches systemd through
`libaccountsservice`. The migration needs adapters for hardware database
lookups, application unit lookup, and session enumeration and monitoring.
The Settings gem must also retain the existing malcontent integration.

For first-login installation from vein, supply a complete version-pinned
core app plan as `QUARTZ_DEFAULT_GEMS` along with `QUARTZ_CLI_STAGE`.
This mode accepts the exact core app allowlist and embeds only the plan.
GNOME runs the installer as the logged-in user. Completed installs are
recorded per app in user state so later logins retry failed downloads
without bringing back apps that the user removed. GCC is available from
the remote and is outside this allowlist.

Replacing the native packages is pending the gem builds and GNOME
integration patches. The Fedora preview's GNOME Shell RPM requires
`gnome-control-center`; removing that RPM before replacing the Shell
integration would leave the preview package set incomplete.

## System package repository

The system manager will use its own repository address, signing key, and
catalog format. A system catalog identifies the hardware target and release
channel. Each package record identifies a versioned system component and
includes its artifact URL, size, checksum, and required and provided
interfaces. A system catalog may contain base deployments, subsystem
runtimes, or supported desktop and init components.

The master manager passes the requested Lisp configuration to the system
manager. The system manager verifies the system catalog and resolves the
component set before downloading artifacts. The resolved set is recorded
with the staged deployment so it can be reproduced during recovery.
Subsystem runtime records also carry the immutable build ID referenced by
gems. The system package repository client is pending.

## Contributing

Read the [contribution guidelines](CONTRIBUTING.md) before proposing a change.

## License

Original quartz code and documentation in this repository are available under the [MIT License](LICENSE). Third-party material and upstream-derived patches remain subject to their applicable licenses and notices. Components packaged in a quartz image retain their respective licenses.
