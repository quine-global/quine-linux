# Built on our Aurora fork (quine-global/aurora), which its own workflow
# builds and publishes to this forge's registry (`stable` for x86_64,
# `stable-arm64` for aarch64; iso.yml picks). Pass e.g.
# --build-arg BASE_IMAGE=ghcr.io/ublue-os/aurora:stable to build on stock
# upstream Aurora instead, or localhost/aurora:stable for a local build of
# the fork.
ARG BASE_IMAGE=forge.in.quineglobal.com/quine-global/aurora:stable

# --- Aurora, upgraded to Fedora's latest packages. ---
# Quine Linux is bleeding edge: it ships what Fedora has today, not only
# what Aurora's stable has caught up to, and we fix what breaks. Every
# stage below starts here, so the builders compile against exactly what
# ships. The kernel stays Aurora's: it comes signed from Universal Blue's
# akmods, paired with the prebuilt kernel modules installed with it.
# UPDATES_STAMP (the Taskfile passes the hour) makes the layer cache redo
# the upgrade instead of keeping the first one forever.
FROM ${BASE_IMAGE} AS updated
ARG UPDATES_STAMP=unset
RUN set -eux; \
    echo "Fedora updates as of ${UPDATES_STAMP}"; \
    dnf upgrade -y --refresh --exclude='kernel*'; \
    # The repo metadata stays (the final stage drops it at its end): every
    # stage below resolves against this same snapshot of the repos, still
    # fresh for the whole build (Fedora's repo files: 6h for updates). Each
    # fetching its own came from different mirrors, and a mirror that hadn't
    # caught up with an update pushed that morning lacked the -devel
    # packages for what this stage had installed (2026-11-16).
    dnf clean packages; \
    # The initramfs holds copies of systemd and friends: rebuild it from the
    # upgraded ones, the way Universal Blue's images build theirs.
    KVER="$(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}')"; \
    TMPDIR=/var/tmp dracut --no-hostonly --kver "$KVER" --reproducible --zstd \
        --add ostree -f "/usr/lib/modules/$KVER/initramfs.img"; \
    chmod 0600 "/usr/lib/modules/$KVER/initramfs.img"

# --- Builds the out-of-tree snd-hda-codec-cs8409 module (iMac19,2 mic fix). ---
# See docs/imac19-2-mic-fix.md and patches/snd-hda-codec-cs8409/ for the full
# story. Kept as its own stage so the build toolchain never lands in the
# final image, and built FROM the same `updated` stage as the final one so the
# kernel-devel headers installed here can never drift out of sync with the
# kernel that actually ships below.
FROM updated AS kmod-builder

RUN set -eux; \
    NVR="$(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}')"; \
    VERSION="$(rpm -q kernel-core --qf '%{VERSION}')"; \
    RELEASE="$(rpm -q kernel-core --qf '%{RELEASE}')"; \
    ARCH="$(rpm -q kernel-core --qf '%{ARCH}')"; \
    echo "Building snd-hda-codec-cs8409 against kernel ${NVR}"; \
    dnf install -y gcc make elfutils-libelf-devel bc perl patch xz; \
    dnf install -y "kernel-devel-${NVR}" \
      || dnf install -y "https://kojipkgs.fedoraproject.org/packages/kernel/${VERSION}/${RELEASE}/${ARCH}/kernel-devel-${NVR}.rpm"; \
    echo "${NVR}" > /kernel-nvr.txt

COPY patches/snd-hda-codec-cs8409/vendor/ /usr/src/snd-hda-codec-cs8409/
COPY patches/snd-hda-codec-cs8409/0001-imac19-2-force-intmike-adc-nid-fallback.patch /tmp/
COPY patches/snd-hda-codec-cs8409/0002-linux-7.1-7.3-hda-abi.patch /tmp/

# --fuzz=0: fail loudly on a context mismatch (e.g. a future kernel bump that
# shifts this file) instead of silently mis-patching.
RUN set -eux; \
    cd /usr/src/snd-hda-codec-cs8409; \
    patch -p1 --fuzz=0 < /tmp/0001-imac19-2-force-intmike-adc-nid-fallback.patch; \
    patch -p1 --fuzz=0 < /tmp/0002-linux-7.1-7.3-hda-abi.patch; \
    make KVER="$(cat /kernel-nvr.txt)"; \
    mkdir -p /output; \
    cp snd-hda-codec-cs8409.ko /output/

# --- Builds Kickoff (the start menu) with our update bar. ---
# Kickoff is QML packed into one plugin of plasma-desktop. This rebuilds
# just that plugin from our fork, quine-global/plasma-desktop, branch
# quine-v<version>: KDE's release of the plasma-desktop version the image
# ships, plus our commits. The final stage puts it in place of the stock
# one. Like kmod-builder, it's built FROM `updated` so it can't drift from
# the Plasma it runs on. kickoff/build.sh does the build; the fork's CI runs
# the same script on each of its commits (README, "Kickoff").
FROM updated AS kickoff-builder

COPY kickoff/ /tmp/kickoff/
RUN /tmp/kickoff/build.sh

# --- Builds System Settings' Accessibility page (kcm_access) from the same
# fork and branch as Kickoff, so the Zoom/Magnifier zoom factor takes a
# decimal point (README, "The Accessibility page"). access/build.sh, -devel
# pinned like kickoff-builder's. The final stage puts it over the stock one.
FROM updated AS access-builder

COPY access/ /tmp/access/
RUN /tmp/access/build.sh

# --- Builds System Settings from our fork, quine-global/systemsettings,
# branch quine-v<version>, so its sidebar keeps two columns however narrow
# the window (README, "System Settings' sidebar"). systemsettings/build.sh,
# -devel pinned like kickoff-builder's. The final stage takes the binary.
FROM updated AS systemsettings-builder

COPY systemsettings/ /tmp/systemsettings/
RUN /tmp/systemsettings/build.sh

# --- Builds libtaskmanager (the task manager's models) with our launch
# feedback (README, "Launch feedback"). taskmanager/build.sh: Fedora's own
# source of the plasma-workspace the image ships, plus
# taskmanager/startup-feedback.patch, -devel pinned like kickoff-builder's.
FROM updated AS taskmanager-builder

COPY taskmanager/ /tmp/taskmanager/
RUN /tmp/taskmanager/build.sh

# --- Builds our taskbar controls, which stand in for Plasma's edit mode
# (README, "The taskbar"): System Settings' Taskbar page and the taskbar's
# right-click menu that opens it (taskbar/build.sh), -devel pinned like
# taskmanager-builder's.
FROM updated AS taskbar-builder

COPY taskbar/ /tmp/taskbar/
RUN /tmp/taskbar/build.sh

# --- Builds Quine Linux's own System Settings pages (README, "Quine Linux
# settings"): the "Quine Linux" category and its App Updates page
# (settings/build.sh), -devel pinned like taskbar-builder's.
FROM updated AS settings-builder

COPY settings/ /tmp/settings/
RUN /tmp/settings/build.sh

# --- Rebuilds what's behind administrator password prompts (README,
# "Administrator prompts"): polkit-qt6-1, polkit-kde (the password dialog)
# and kio-admin (Dolphin's "Act as Administrator"), each from Fedora's own
# source RPM of the version the image ships, plus our patch in admin-auth/.
FROM updated AS admin-auth-builder

COPY admin-auth/ /tmp/admin-auth/
RUN /tmp/admin-auth/build.sh

# --- Rebuilds KWin from our fork (README, "Packages built from our forks"):
# Fedora's own source RPM of the version the image ships, plus the commits on
# quine-global/kwin's quine-v<version> branch (menus you can drag through,
# popups that close after unlocking, no screenshot crash without a GPU).
FROM updated AS kwin-builder

COPY forks/ /tmp/forks/
COPY xdg-desktop-portal/build.sh /tmp/forks/rebuild.sh
RUN /tmp/forks/build.sh kwin kwin mirror-kde-kwin 'quine-v{V}' 'v{V}'

# --- Rebuilds xdg-desktop-portal so sandboxed apps can trash files whatever
# the trash folder's permissions, and are told why when trashing fails
# (README, "The Trash portal"): Fedora's own source RPM of the version the
# image ships, plus xdg-desktop-portal/*.patch.
FROM updated AS xdg-desktop-portal-builder

COPY xdg-desktop-portal/ /tmp/xdg-desktop-portal/
RUN /tmp/xdg-desktop-portal/build.sh

# --- Rebuilds kde-gtk-config with upstream's libadwaita colours
# (kde-gtk-config/*.patch, from its master; README "Central Package"), the
# same way, with xdg-desktop-portal's script. Drop once Plasma ships them.
FROM updated AS kde-gtk-config-builder

COPY xdg-desktop-portal/build.sh /tmp/rebuild.sh
COPY kde-gtk-config/ /tmp/kde-gtk-config/
RUN /tmp/rebuild.sh kde-gtk-config /tmp/kde-gtk-config

# --- Rebuilds rpm-ostree from our fork, so update checks (`rpm-ostree upgrade
# --check`, Discover) find new images on machines with layered packages
# (README, "Update checks with layered packages"): Fedora's own source RPM of
# the version the image ships, plus quine-global/rpm-ostree's commits on main
# that upstream lacks (README, "Packages built from our forks"). The clones
# aren't cached on their own: these stages are redone whenever `updated` is,
# which UPDATES_STAMP makes every hour.
FROM updated AS rpm-ostree-builder

COPY forks/ /tmp/forks/
COPY xdg-desktop-portal/build.sh /tmp/forks/rebuild.sh
RUN /tmp/forks/build.sh rpm-ostree rpm-ostree mirror-coreos-rpm-ostree main main

# --- Python packages for our scripts (quine-app-updates), with uv. ---
# python/pyproject.toml lists them and python/uv.lock pins each version and
# its sdist's hash (`uv sync --frozen` refuses anything else). They go into
# a venv on the system's python3 at /usr/lib/quine-linux/python, which the
# scripts' shebangs name, so they don't depend on which python3-* RPMs the
# base happens to ship. Built FROM `updated`: compiled against the Python and
# GLib that ship. PyGObject and pycairo have no Linux wheels on PyPI, hence
# the compiler and -devel packages, which stay in this stage. (quine-update,
# System Update, uses Fedora's python3-pyqt6 instead: its RPM, below.)
FROM updated AS python-builder

RUN dnf install -y --setopt=install_weak_deps=False uv gcc pkgconf-pkg-config \
      python3-devel gobject-introspection-devel cairo-devel cairo-gobject-devel

COPY python/pyproject.toml python/uv.lock /src/

RUN cd /src && \
    UV_PYTHON_DOWNLOADS=never UV_COMPILE_BYTECODE=1 UV_CACHE_DIR=/tmp/uv-cache \
    UV_PROJECT_ENVIRONMENT=/usr/lib/quine-linux/python \
      uv sync --frozen --no-dev --python /usr/bin/python3

# --- Final image. ---
FROM updated AS final

COPY overlay/ /

# alsa-tools provides hda-verb, used by cs8409-intmike-power-fixup.service.
RUN dnf install -y alsa-tools

# cloud-utils-growpart: growpart, which grow-root
# (quine-grow-root.service) grows the root partition with when the disk
# image is written to a bigger disk.
RUN dnf install -y cloud-utils-growpart

# The venv quine-app-updates runs on (python-builder, above): PyGObject, for
# GLib's key file parser, which quine-app-updates reads and writes Flatpak
# apps' menu entries with. The check makes sure it comes from the venv.
COPY --from=python-builder /usr/lib/quine-linux/python/ /usr/lib/quine-linux/python/
RUN /usr/lib/quine-linux/python/bin/python3 -c \
      'import gi; from gi.repository import GLib; assert gi.__file__.startswith("/usr/lib/quine-linux/python/"), gi.__file__; print("PyGObject", gi.__version__, "from", gi.__file__)'

# calligra-words, tailscale, teamviewer: NOT baked in here -- layer-wizard
# (already installed below) ships them as built-in recipes instead, so
# they're install-on-demand per machine rather than forced onto every
# system, and the recipes work on any rpm-ostree bootc system running
# layer-wizard, not just this image.

# Removes apps from the base image's default set that don't belong in ours.
# Native RPMs: plasma-welcome (Welcome Center), Sunshine (game-stream host),
# KDE Connect (phone pairing: notifications, files and clipboard between a
# phone and the computer; kde-connect, its daemon and libs, which nothing
# else needs), KDebugSettings (turns Qt debug-log categories on and off; a
# developer tool), KWalletManager (browses the wallet's saved passwords; the
# wallet itself, kwalletd, stays, and so do the apps that use it).
RUN dnf remove -y plasma-welcome Sunshine kde-connect kdeconnectd kde-connect-libs \
      kdebugsettings kwalletmanager5

# The terminal's welcome banner (Universal Blue's ublue-motd: a template and
# a random tip, shown by every new shell) says Quine Linux, not Aurora. Only
# the name: the commands, links and the image line stay as they are.
RUN set -eux; \
    d=/usr/share/ublue-os/motd; \
    grep -q 'Aurora' "$d/template.md"; \
    sed -i 's/Aurora/Quine Linux/g' "$d/template.md" "$d"/tips/*.md; \
    ! grep -rq 'Aurora' "$d"; \
    grep -q '^# Welcome to Quine Linux' "$d/template.md"

# System Update is ours (quine-update, a window that shows the update as it
# runs: the quine-update RPM, below), the one way to update; Aurora's, which
# runs `ujust update` in a terminal, is hidden so search doesn't offer both.
RUN set -eux; \
    f=/usr/share/applications/dev.getaurora.system-update.desktop; \
    grep -q '^\[Desktop Entry\]' "$f"; \
    sed -i '/^\[Desktop Entry\]/a NoDisplay=true' "$f"; \
    grep -q '^NoDisplay=true' "$f"

# Falkon on the taskbar in place of the default browser (Firefox) in Aurora's
# panel layout (both of its look-and-feel themes), for new users. Users who
# already have a panel get the same from Plasma update scripts
# (overlay/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/:
# 91-quine-pin-falkon.js, 92-quine-unpin-browser.js).
RUN set -eux; \
    for f in /usr/share/plasma/look-and-feel/dev.getaurora.*/contents/layouts/org.kde.plasma.desktop-layout.js; do \
      grep -q '"preferred://browser",' "$f"; \
      sed -i 's|"preferred://browser",$|"applications:org.kde.falkon.desktop",|' "$f"; \
      grep -q '"applications:org.kde.falkon.desktop",' "$f"; \
      ! grep -q 'preferred://browser' "$f" || exit 1; \
    done

# Elarun on new desktops, over Aurora's (login screen: overlay/usr/lib/plasmalogin).
RUN sed -i 's|"/usr/share/backgrounds/default.jxl"|"file:///usr/share/wallpapers/Elarun/"|' /usr/share/plasma/look-and-feel/dev.getaurora.*/contents/plasmoidsetupscripts/org.kde.plasma.folder.js

# No edit mode (README, "The taskbar"): the shell is locked, panels don't
# float, and our Taskbar page in System Settings (taskbar-builder, above)
# moves the taskbar and changes its widgets instead
# (overlay/usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/92-quine-taskbar-locked.js).
# - Plasma's unlock_widgets.js, a one-time Plasma 5 to 6 migration, would
#   unlock it again: update scripts run in directory order, so it can run
#   after ours.
# - Right-clicking a panel shows our menu (com.quineglobal.taskbarmenu: Taskbar
#   Settings…) instead of Plasma's (Enter Edit Mode, Add Widgets): the
#   shell's defaults, for users whose config doesn't name one; the update
#   script sets it for those whose config does.
RUN set -eux; \
    shell=/usr/share/plasma/shells/org.kde.plasma.desktop/contents; \
    grep -q 'locked = false' "$shell/updates/unlock_widgets.js"; \
    rm "$shell/updates/unlock_widgets.js"; \
    sed -i '/^\[Panel\]\[ContainmentActions\]$/,/^\[/ s/^RightButton;NoModifier=.*/RightButton;NoModifier=com.quineglobal.taskbarmenu/' "$shell/defaults"; \
    sed -n '/^\[Panel\]\[ContainmentActions\]$/,/^\[/p' "$shell/defaults" | grep -qx 'RightButton;NoModifier=com.quineglobal.taskbarmenu'; \
    sed -n '/^\[Desktop\]\[ContainmentActions\]$/,/^\[/p' "$shell/defaults" | grep -qx 'RightButton;NoModifier=org.kde.contextmenu'

# Central Package (Bazaar): our name and logo on its Curated page, over
# Aurora's (/etc/bazaar/curated.yaml, from Aurora's common layer; Bazaar
# reads it from the host as /run/host/etc/bazaar). The logo is
# overlay/etc/bazaar/quine-logo.png; Aurora's came from getaurora.dev.
RUN set -eux; \
    f=/etc/bazaar/curated.yaml; \
    test -f /etc/bazaar/quine-logo.png; \
    grep -q 'title: "Aurora Recommends"' "$f"; \
    grep -q 'https://getaurora.dev/aurora-trans.svg' "$f"; \
    sed -i -e 's|title: "Aurora Recommends"|title: "Quine Recommends"|' \
           -e 's|https://getaurora.dev/aurora-trans.svg|file:///run/host/etc/bazaar/quine-logo.png|' \
           -e 's|alt: "Aurora Logo"|alt: "Quine Linux logo"|' "$f"; \
    ! grep -n 'Aurora Recommends\|getaurora.dev/aurora-trans\|Aurora Logo' "$f"

# Our name, over Aurora's, in os-release: what the installer (its title and
# "Let's install ... now"), Plasma's About page and fastfetch show, and new
# installs' default hostname. Aurora's build (18-image-info.sh) wrote these;
# its version stays, as the image's build version. ID=aurora and
# VARIANT_ID stay too: Universal Blue's tooling (ujust, uupd, image-info)
# reads them.
RUN set -eux; \
    f=/usr/lib/os-release; \
    sed -i -e 's|^NAME=.*|NAME="Quine Linux"|' \
           -e 's|^PRETTY_NAME="Aurora|PRETTY_NAME="Quine Linux|' \
           -e 's|^DEFAULT_HOSTNAME=.*|DEFAULT_HOSTNAME="quine-linux"|' \
           -e 's|^HOME_URL=.*|HOME_URL="https://linux.quineglobal.com"|' "$f"; \
    grep -E '^(NAME|PRETTY_NAME|ID|DEFAULT_HOSTNAME|HOME_URL)=' "$f"; \
    grep -q '^NAME="Quine Linux"' "$f"; \
    grep -q '^PRETTY_NAME="Quine Linux' "$f"

COPY --from=kmod-builder /output/snd-hda-codec-cs8409.ko /tmp/snd-hda-codec-cs8409.ko

# Installs into .../extra/. That alone doesn't beat the in-tree copy under
# .../kernel/...: with no depmod config the two rank equally and depmod keeps
# whichever it reads first, which on the CI builders was the in-tree one
# (until 2026-11-21 every image shipped Fedora's driver). The overlay's
# usr/lib/depmod.d/quine-cs8409.conf makes extra/ win; the check below stops
# the build if it ever doesn't.
# Out of the image 2026-12-01 (e8a0adf) on suspicion of the iMac's suspend
# hangs, back the same day as a canary, with quine-pm-trace.service to name
# the device if a resume hangs again (docs/imac19-2-mic-fix.md,
# "Suspend hang").
RUN set -eux; \
    NVR="$(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}')"; \
    mkdir -p "/usr/lib/modules/${NVR}/extra"; \
    mv /tmp/snd-hda-codec-cs8409.ko "/usr/lib/modules/${NVR}/extra/snd-hda-codec-cs8409.ko"; \
    depmod -a "${NVR}"; \
    # modinfo reports /lib/modules/... (/lib is a symlink to usr/lib), so
    # compare resolved paths.
    test "$(realpath "$(modinfo -k "${NVR}" -n snd-hda-codec-cs8409)")" \
      = "/usr/lib/modules/${NVR}/extra/snd-hda-codec-cs8409.ko"

# Broadcom's wl driver, for the Wi-Fi in 2011-2015 Macs (docs/MACS.md,
# "Broadcom Wi-Fi"). Our Aurora fork installs it, signed by Universal Blue for
# this kernel, and keeps it off; the overlay's 70-quine-wl.rules turns it on
# for the chips that need it. x86_64 only: Broadcom has no other build. Stops
# the build if the module is missing, or if a blacklist would take Wi-Fi away
# from machines the in-tree drivers run.
RUN set -eux; \
    if [ "$(uname -m)" = x86_64 ]; then \
        modinfo -k "$(rpm -q kernel-core --qf '%{VERSION}-%{RELEASE}.%{ARCH}')" -n wl; \
        grep -qx 'blacklist wl' /usr/lib/modprobe.d/quine-wl.conf; \
        test ! -e /usr/lib/modprobe.d/broadcom-wl-blacklist.conf; \
    fi; \
    test -x /usr/libexec/quine-linux/wl-bind; \
    udevadm verify --no-style /usr/lib/udev/rules.d/70-quine-wl.rules

# Our own apps, from the forge's `quine` RPM group: each repo's rpm.yml
# builds and uploads them (quine-global/layer-wizard, dnf-package-store,
# swap-watchdog, quine-update, quine-shutdown-screen, quine-skins). The repo is only used
# here, not left configured: the apps update with the image. kdotool, which swap-watchdog
# drives, is Fedora's; so is python3-pyqt6, quine-update's Qt bindings.
# quine-update is System Update and everything around it (README "System
# Update"); its preset enables quine-update-check.timer, the status
# Kickoff's update bar shows. The checks: that, and that PyQt6 is Fedora's,
# on the image's Qt. quine-shutdown-screen dims the screen while shutting
# down, restarting or logging out (README "The shutdown screen"); its preset
# enables quine-shutdown-screen.service for every user. quine-skins is Skins
# (README "Skins").
# Forgejo signs the repository metadata, not the packages, so dnf checks the
# metadata (repo_gpgcheck), which pins each package's checksum.
RUN dnf install -y \
      --repofrompath=quine,https://forge.in.quineglobal.com/api/packages/quine-global/rpm/quine \
      --setopt=quine.gpgcheck=0 --setopt=quine.repo_gpgcheck=1 \
      --setopt=quine.gpgkey=https://forge.in.quineglobal.com/api/packages/quine-global/rpm/repository.key \
      layer-wizard dnf-package-store swap-watchdog quine-update quine-shutdown-screen quine-skins && \
    systemctl is-enabled quine-update-check.timer && \
    systemctl --global is-enabled quine-shutdown-screen.service && \
    /usr/bin/python3 -c 'from PyQt6 import QtCore, QtQml, QtQuick, QtDBus; print("PyQt6", QtCore.PYQT_VERSION_STR, "on Qt", QtCore.QT_VERSION_STR)' && \
    rpm -qf "$(/usr/bin/python3 -c 'import PyQt6.QtCore as m; print(m.__file__)')" | grep -q '^python3-pyqt6'

# Kickoff with our update bar (kickoff-builder, above), over plasma-desktop's.
COPY --from=kickoff-builder /out/usr/lib64/qt6/plugins/plasma/applets/org.kde.plasma.kickoff.so \
     /usr/lib64/qt6/plugins/plasma/applets/org.kde.plasma.kickoff.so

# The Accessibility page from our fork (access-builder, above), over
# plasma-desktop's. Only the plugin: its QML is compiled into it.
COPY --from=access-builder /out/usr/lib64/qt6/plugins/plasma/kcms/systemsettings/kcm_access.so \
     /usr/lib64/qt6/plugins/plasma/kcms/systemsettings/kcm_access.so

# System Settings from our fork (systemsettings-builder, above), over
# plasma-systemsettings'. Only the binary: its QML is compiled into it.
COPY --from=systemsettings-builder /out/usr/bin/systemsettings /usr/bin/systemsettings

# libtaskmanager with our launch feedback (taskmanager-builder, above), over
# plasma-workspace-libs': the same file name, which libtaskmanager.so.6 links to.
COPY --from=taskmanager-builder /out/usr/lib64/ /usr/lib64/

# The Taskbar page and the taskbar's right-click menu (taskbar-builder, above).
COPY --from=taskbar-builder /out/usr/ /usr/
# Quine Linux's System Settings pages (settings-builder, above).
COPY --from=settings-builder /out/usr/ /usr/

# polkit-qt6-1, polkit-kde and kio-admin with our patches (admin-auth-builder,
# above): the same versions as Fedora's, release <Fedora's>.quine, so they
# replace them as packages (rpm -V stays clean).
COPY --from=admin-auth-builder /out/ /tmp/admin-auth-rpms/
RUN dnf install -y /tmp/admin-auth-rpms/*.rpm && \
    rpm -q polkit-qt6-1 polkit-kde kio-admin | tee /dev/stderr | grep -c '\.quine\.' | grep -qx 3 && \
    rm -rf /tmp/admin-auth-rpms

# KWin from our fork (kwin-builder, above), the same way:
# Fedora's version, release <Fedora's>.quine.
COPY --from=kwin-builder /out/ /tmp/kwin-rpms/
RUN dnf install -y /tmp/kwin-rpms/*.rpm && \
    rpm -q kwin kwin-common kwin-libs | tee /dev/stderr | grep -c '\.quine\.' | grep -qx 3 && \
    rm -rf /tmp/kwin-rpms

# xdg-desktop-portal with our trash patches (xdg-desktop-portal-builder,
# above), the same way: Fedora's version, release <Fedora's>.quine.
COPY --from=xdg-desktop-portal-builder /out/ /tmp/xdg-desktop-portal-rpms/
RUN dnf install -y /tmp/xdg-desktop-portal-rpms/*.rpm && \
    rpm -q xdg-desktop-portal | tee /dev/stderr | grep -q '\.quine\.' && \
    rm -rf /tmp/xdg-desktop-portal-rpms

# kde-gtk-config with libadwaita colours (kde-gtk-config-builder, above).
COPY --from=kde-gtk-config-builder /out/ /tmp/kde-gtk-config-rpms/
RUN dnf install -y /tmp/kde-gtk-config-rpms/*.rpm && \
    rpm -q kde-gtk-config | tee /dev/stderr | grep -q '\.quine\.' && \
    test -f /usr/share/themes/Breeze/adwaita_colors.css && \
    rm -rf /tmp/kde-gtk-config-rpms

# rpm-ostree from our fork (rpm-ostree-builder, above): Fedora's version,
# release <Fedora's>.quine.
COPY --from=rpm-ostree-builder /out/ /tmp/rpm-ostree-rpms/
RUN dnf install -y /tmp/rpm-ostree-rpms/*.rpm && \
    rpm -q rpm-ostree rpm-ostree-libs | tee /dev/stderr | grep -c '\.quine\.' | grep -qx 2 && \
    rm -rf /tmp/rpm-ostree-rpms

# Updates are signed (README "Signed images"): images from the name installed
# systems update from must carry a GPG signature by the "Quine Global
# Packages" key (overlay/etc/pki/containers/quine-linux.gpg), found where
# overlay/etc/containers/registries.d/quine-linux.yaml says. Added to the
# base image's policy rather than replacing it
# (overlay/usr/libexec/quine-linux/add-image-signing-policy).
RUN /usr/libexec/quine-linux/add-image-signing-policy && \
    grep -q '"registry.quineglobal.com/quine-linux"' /etc/containers/policy.json

# The start menu: the menu tree (menu/, README "The menu tree") becomes
# Plasma's menu file, and its names and .hidden go into the apps' menu
# entries. After every step that installs apps, so it sees them all.
COPY menu/ /usr/share/quine-linux/menu/
RUN /usr/libexec/quine-linux/build-menu && \
    grep -q quine-menu- /etc/xdg/menus/plasma-applications.menu

# System-level units are enabled explicitly.
# quine-data-disk-relabel.service: once, after an install with a data disk.
# quine-app-launchers.{path,service}: Flatpak apps' menu entries open through
# quine-app-updates, which updates an app as it opens (README "App updates on
# launch").
# quine-grow-root.service: the root fills its disk when the disk image was
# written to a bigger one (overlay/usr/libexec/quine-linux/grow-root).
# quine-compress-os.service: compresses the OS files on btrfs, at boot and
# after updates (overlay/usr/libexec/quine-linux/compress-os).
# quine-pm-trace.service (iMacs only): names the device a hung resume was
# in, at the next boot (overlay/usr/libexec/quine-linux/pm-trace;
# docs/imac19-2-mic-fix.md, "Suspend hang").
# quine-plasma-setup-handoff.path: ends first-boot setup's session if its
# own logout stalls (overlay/usr/libexec/quine-linux/plasma-setup-handoff).
RUN systemctl enable rpm-ostree-cleanup.timer cs8409-intmike-power-fixup.service \
      quine-data-disk-relabel.service \
      quine-app-launchers.path quine-app-launchers.service quine-grow-root.service \
      quine-compress-os.service \
      quine-pm-trace.service quine-plasma-setup-handoff.path

# User units, for every user (links in /etc/systemd/user/). A preset file
# alone doesn't do it: nothing runs `systemctl --global preset` for files
# laid into the image. overlay/usr/lib/systemd/user-preset/90-quine-linux.preset
# lists the same. disk-cleanup.timer: weekly cleanup. ssh-agent.socket and
# gpg-agent.socket: both agents, socket-activated. gpg-agent's ssh socket
# (gpg-agent-ssh.socket) stays off, so SSH keys go to ssh-agent only.
# quine-app-launchers.{path,service}: the same as the system ones, for apps
# in the user's own Flatpak installation. quine-gtk4-flag-border.service: the
# GTK4 window border, at each login (overlay/usr/libexec/quine-linux/
# gtk4-flag-border).
RUN systemctl --global enable disk-cleanup.timer ssh-agent.socket gpg-agent.socket \
      quine-app-launchers.path quine-app-launchers.service \
      quine-gtk4-flag-border.service && \
    systemctl --global disable gpg-agent-ssh.socket && \
    test -L /etc/systemd/user/sockets.target.wants/ssh-agent.socket && \
    test -L /etc/systemd/user/sockets.target.wants/gpg-agent.socket && \
    test ! -e /etc/systemd/user/sockets.target.wants/gpg-agent-ssh.socket && \
    test ! -e /usr/lib/systemd/user/sockets.target.wants/gpg-agent-ssh.socket

# Our RPM repo (README "Our RPM repo"), for what users install themselves:
# with priority, our builds (qtermwidget) win over Fedora's. Added last, so
# none of the build's own dnf installs above see it: it would win there too,
# with gpgcheck=1.
COPY repos/quine-linux.repo /etc/yum.repos.d/quine-linux.repo
COPY repos/RPM-GPG-KEY-quine-packages repos/RPM-GPG-KEY-quine-forge /etc/pki/rpm-gpg/
# gpg gets a throwaway home: /root is a link to /var/roothome, which doesn't
# exist at build time, so gpg can't make ~/.gnupg there.
RUN grep -q '^priority=10$' /etc/yum.repos.d/quine-linux.repo && \
    export GNUPGHOME=$(mktemp -d) && \
    gpg --batch --with-colons --import-options show-only \
      --import /etc/pki/rpm-gpg/RPM-GPG-KEY-quine-packages 2>/dev/null | \
      grep -q '^fpr:*06249465F4C6A0A851211266772797169CE1D647:' && \
    rm -rf "$GNUPGHOME"

# Credits (README "Credits"): who made what's in the image, for System
# Settings' Credits page. After every step that installs or removes anything.
COPY credits/extra.json /usr/share/quine-linux/credits-extra.json
RUN /usr/libexec/quine-linux/build-credits

# Last: the repo metadata the `updated` stage kept for the build's stages,
# and anything since. Not part of the system.
RUN dnf clean all && rm -rf /var/cache/libdnf5
