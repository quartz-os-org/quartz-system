#!/bin/sh
set -eu

# This script runs inside the disposable build container.
IFS= read -r password
if [ -z "$password" ]; then
    echo "A nonempty GNOME preview password is required." >&2
    exit 2
fi

if [ "${QUARTZ_INSTALLER_LIVE:-}" = 1 ]; then
    useradd --no-create-home --shell /bin/bash quartz
    # The live session is disposable. Installed systems configure GDM separately.
    sed -i '/^\[daemon\]/a AutomaticLoginEnable=True\nAutomaticLogin=quartz' /etc/gdm/custom.conf
else
    useradd --no-create-home --shell /bin/bash --groups wheel quartz
fi
printf 'quartz:%s\n' "$password" | chpasswd
unset password
passwd -l root

install -Dm0644 /quartz-gnome/quartz-var-setup.service \
    /etc/systemd/system/quartz-var-setup.service
install -Dm0644 /quartz-gnome/quartz-preview-home.service \
    /etc/systemd/system/quartz-preview-home.service
install -Dm0755 /quartz-gnome/seed-gems.sh /usr/libexec/quartz-seed-gems
systemctl enable gdm.service NetworkManager.service quartz-preview-home.service
systemctl set-default graphical.target

# Keep the upstream greeter without the package vendor's logo. Preparing
# colord's configuration directory at build time lets its unit keep /etc read-only.
printf '%s\n' '[org.gnome.login-screen]' "logo=''" \
    > /usr/share/glib-2.0/schemas/zz-quartz-preview.gschema.override
glib-compile-schemas /usr/share/glib-2.0/schemas
install -dm0755 -o colord -g colord /etc/colord
rpm -qa --qf '%{NAME}-%{VERSION}-%{RELEASE}.%{ARCH}\n' | sort > /usr/share/quartz-packages.txt

# Keep a read-only base. Services get a temporary /var with the packaged
# directory layout underneath it. The deployer mounts Quartz state separately.
mkdir -p /var/lib/quartz /usr/lib/quartz/var-template /home
cp -a /var/. /usr/lib/quartz/var-template/
printf '%s\n' \
    'overlay /var overlay lowerdir=/usr/lib/quartz/var-template,upperdir=/run/quartz-var/upper,workdir=/run/quartz-var/work,x-systemd.requires=quartz-var-setup.service 0 0' \
    > /etc/fstab
printf '%s\n' 'LANG=en_US.UTF-8' > /etc/locale.conf
: > /etc/machine-id

# Preserve the package inventory and Fedora's own release information.
rm -f /etc/os-release
cat > /etc/os-release <<'EOF'
NAME="Quartz"
ID=quartz
PRETTY_NAME="Quartz GNOME development preview"
EOF
