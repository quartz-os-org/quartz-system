# GNOME preview for x86-64 QEMU

This profile brings up GNOME on Wayland with GDM and systemd. The Weston
preview and live ISO use their existing Buildroot profile. Fedora 45 provides
a coherent GNOME stack for this bring-up. The container image is pinned by
digest and the root records its resolved RPMs in
`/usr/share/quartz-packages.txt`. The package repositories are still live.

| Desktop and init | Status |
| --- | --- |
| Weston and BusyBox | Existing development preview |
| GNOME and systemd | GNOME 51 QEMU development preview |
| GNOME with another init | Untested. Requires separate validation of logind, GDM account lookup, and GNOME user service units. |

## Build a local preview

Use Linux with Docker, Guile, and QEMU. First build the existing Buildroot
profile to obtain its x86-64 kernel configuration, source archive, and host
toolchain. Run the commands below from `quartz-system` with both checkouts and
outputs on the Linux filesystem.

```sh
BUILDROOT=/path/to/buildroot-2026.02
sh board/gnome/build-kernel.sh \
    "$BUILDROOT/dl/linux/linux-6.18.7.tar.xz" \
    out/build/linux-6.18.7/.config \
    "$PWD/out/host/bin/x86_64-buildroot-linux-gnu-" \
    out/gnome/kernel

mkdir -p out/gnome
(umask 077 && openssl rand -hex 8 > out/gnome/login-password)
guile deploy-gnome.scm profiles/x86_64-qemu-gnome.scm \
    out/gnome/kernel/kernel out/gnome/releases gnome-a out/gnome/login-password
```

Build preview images for local use. The test account `quartz` uses the supplied
password, and the artifact carries that account's password hash. Keep the file
and preview artifact out of public release uploads.

## Boot and check the session

Use the [Quartz deployment manager](https://github.com/quartz-os-org/quartz-deploy)
with a fresh deployment directory. The GNOME root and kernel are separate from
the Weston VM.

```sh
mkdir -p out/gnome/vm
sudo python3 ../quartz-deploy/vm-deploy.py out/gnome/vm init --size-gib 12
sudo python3 ../quartz-deploy/vm-deploy.py out/gnome/vm stage out/gnome/releases/gnome-a
python3 ../quartz-deploy/vm-deploy.py out/gnome/vm boot --memory-mib 3072 --cpus 4
```

Sign in through GDM as `quartz`. Open Files, log out, and sign in again.
From the serial console, use `loginctl list-sessions` and
`loginctl show-session SESSION_ID -p Type -p Class -p State` to verify the
graphical session. Check that `/` is read-only and `/home` and
`/var/lib/quartz` are writable Btrfs mounts. The rest of `/var` uses a
temporary overlay with the packaged state as its lower layer.

This profile tests GNOME integration on the QEMU VirtIO GPU with software
rendering. The greeter and session can take tens of seconds to initialize
under software rendering. Installer and production account provisioning are
separate work.

## Native smoke test

Compile `native-smoke.c` once with the Buildroot toolchain and record the
executable's SHA-256. Install that executable under the preview user's home
on the first deployment. On a second deployment, compare the checksum and
run the same installed file. The test exercises the existing Linux loader
and libc. A Quartz application ABI conformance test needs a published
Quartz interface and an archived client that calls it.

## Live demo ISO

This image boots directly to a disposable GNOME session in x86-64 QEMU.
The base is a read-only SquashFS on the ISO with a writable RAM overlay.
Applications, downloads, and settings changes made during the demo reset
on reboot. The image has no installer and needs no virtual hard disk.

Build the GNOME kernel with `build-kernel.sh` and assemble a GNOME release
with `QUARTZ_CLI_STAGE` as described in the main README. Use a release without
the installer profile. The ISO build also needs static x86-64 BusyBox,
cpio, shared-mime-info, squashfs-tools, xorriso, and the BIOS and
UEFI GRUB image tools. Build libquartz and the GNOME gem adapter on a host
with the GLib development headers.

Prepare one bundle per entry in `core-gems.tsv`, named `<gem-id>.gem`.
Verify Console and Files with `gem-remote --download` against the official
vein key. Build Software from the [quartz patch series](../../patches/gnome-software/README.md).
The other nine use `stage-preview-app.sh` in the Fedora demo SDK.
Install the matching application RPM from `demo-app-rpms.txt` in that
container, stage it in a new directory, and pack the directory with
`gem pack`. These are demo builds
against the Fedora preview. In particular, Disks uses the base UDisks service
and other apps still use services and libraries from the preview stack.

Download the signed GCC gem to the build host with `gem-remote --download`.
The staging command copies its launch checksum into the image. It stages
only the core app payloads listed in `core-gems.tsv`.

```sh
bash board/gnome/stage-demo.sh /path/to/gem /path/to/core-gems \
    /path/to/verified-gcc.gem /path/to/new-demo-stage
sudo bash build-gnome-iso.sh /path/to/gnome-release /path/to/static-busybox \
    /path/to/new-demo-stage /path/to/gem out/quartz-gnome-live-x86_64.iso
qemu-system-x86_64 -m 4096 -smp 4 -cdrom out/quartz-gnome-live-x86_64.iso \
    -boot d -vga none -device virtio-vga -device virtio-tablet-pci \
    -nic user,model=virtio-net-pci
```

Open Applications in Files to see the preinstalled bundles. Open **Scheme
Shell** from the app grid, then enter `(install "gcc")` to fetch GCC from vein
and `(remove "gcc")` to remove it. Use `(run "quartz-demo-gcc" "--version")`
to invoke the installed compiler. **Software** in the app grid opens the
patched GNOME Software gem. Its demo catalog offers GCC through the same
client and signed vein catalog. The demo runner permits the exact bundles
verified for this image. It runs unprivileged and is development tooling.
