ARG FEDORA_VERSION=44

FROM quay.io/fedora/fedora-bootc:${FEDORA_VERSION}

ARG FEDORA_VERSION

# Apply kernel arguments
COPY --chmod=0644 system/usr/lib/bootc/kargs.d/ /usr/lib/bootc/kargs.d/

# Set timezone
RUN ln -sf /usr/share/zoneinfo/Europe/Bucharest /etc/localtime

# Configure dnf
COPY --chmod=0644 system/etc/dnf/dnf.conf /etc/dnf/dnf.conf

# Add dnf repositories
RUN dnf install -y dnf5-plugins \
    && dnf install -y \
    "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VERSION}.noarch.rpm" \
    "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VERSION}.noarch.rpm" \
    && dnf install -y --nogpgcheck --repofrompath 'terra,https://repos.fyralabs.com/terra$releasever' terra-release terra-gpg-keys \
    && dnf config-manager addrepo --from-repofile=https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo \
    && dnf clean all

# Install core packages
RUN dnf install -y \
    zsh \
    git \
    wget \
    jq \
    fzf \
    ripgrep \
    btop \
    stow \
    kernel-modules-extra \
    NetworkManager-wifi \
    bluez \
    && dnf clean all

# niri-git: 26.04 only does DMA-BUF screencasts, which breaks SHM-only
# capture clients (Discord's capture_linux). SHM support landed post-26.04.
# priority=1 is required: the COPR's 0.0.git.NNNN versions sort below 26.04.
# @todo: move back to the stock niri package once the fix is fully released.
RUN printf '%s\n' \
    '[copr:copr.fedorainfracloud.org:yalter:niri-git]' \
    'name=Copr repo for niri-git owned by yalter' \
    'baseurl=https://download.copr.fedorainfracloud.org/results/yalter/niri-git/fedora-$releasever-$basearch/' \
    'type=rpm-md' \
    'gpgcheck=1' \
    'gpgkey=https://download.copr.fedorainfracloud.org/results/yalter/niri-git/pubkey.gpg' \
    'repo_gpgcheck=0' \
    'enabled=1' \
    'enabled_metadata=1' \
    'priority=1' \
    > /etc/yum.repos.d/_copr_yalter_niri-git.repo \
    && dnf clean all

# Install desktop packages
RUN dnf copr enable \
    atim/xpadneo \
    && dnf install -y \
    greetd \
    greetd-tuigreet \
    \
    niri \
    waybar \
    zenity \
    swaybg \
    swayidle \
    swaylock-effects \
    SwayNotificationCenter \
    playerctl \
    pavucontrol \
    grimshot \
    \
    adwaita-icon-theme \
    google-noto-color-emoji-fonts \
    glibc-langpack-en \
    xwayland-satellite \
    xdg-desktop-portal \
    xdg-desktop-portal-gtk \
    gnome-keyring-pam \
    xpadneo \
    solaar \
    easyeffects \
    \
    alacritty \
    distrobox \
    zed \
    brave-browser \
    steam \
    protontricks \
    && dnf clean all

# Install MultiViewer for F1 (fetches latest RPM from their API)
# RUN MULTIVIEWER_RPM_URL=$(curl -s https://api.multiviewer.app/api/v1/releases/latest | jq -r '.downloads[] | select(.platform == "linux_rpm") | .url') \
#     && dnf install -y "${MULTIVIEWER_RPM_URL}" \
#     && dnf clean all

# Copy assets
COPY --chmod=0644 system/usr/share/backgrounds/default.jpg /usr/share/backgrounds/default.jpg
COPY --chmod=0644 system/usr/share/backgrounds/fall /usr/share/backgrounds/fall
COPY --chmod=0644 system/usr/share/backgrounds/winter /usr/share/backgrounds/winter
COPY --chmod=0644 system/usr/share/fonts/caskaydia-cove-nf /usr/share/fonts/caskaydia-cove-nf
# COPY --chmod=0644 system/usr/share/fonts/noto-color-emoji /usr/share/fonts/noto-color-emoji
RUN fc-cache -f /usr/share/fonts/caskaydia-cove-nf
# RUN fc-cache -f /usr/share/fonts/noto-color-emoji

# Set default system configuration
COPY --chmod=0644 home/alacritty/.config/alacritty/ /etc/alacritty/
COPY --chmod=0644 home/niri/.config/niri/ /etc/niri/
COPY --chmod=0644 home/waybar/.config/waybar/ /etc/xdg/waybar/
COPY --chmod=0644 home/swaylock/.config/swaylock/ /etc/swaylock/
COPY --chmod=0644 home/fuzzel/.config/fuzzel/ /etc/xdg/fuzzel/

# Set bluetooth configuration
COPY --chmod=0644 system/etc/bluetooth/main.conf /etc/bluetooth/main.conf
RUN systemctl enable bluetooth.service

# Set dconf system defaults
COPY --chmod=0644 system/etc/dconf/profile/user /etc/dconf/profile/user
COPY --chmod=0644 system/etc/dconf/db/local.d/ /etc/dconf/db/local.d/
RUN dconf update

# Disable default bootc upgrader (not ideal in desktop environments since it could reboot silently every 8 hours)
RUN systemctl mask bootc-fetch-apply-updates.timer
RUN systemctl mask bootc-fetch-apply-updates.service

# Copy distrobox config
COPY --chmod=0644 system/usr/lib/distrobox/ /usr/lib/distrobox/

# Copy local scripts
COPY --chmod=0755 system/usr/local/bin/ /usr/local/bin/

# Copy systemd services
COPY --chmod=0644 system/usr/lib/systemd/system/ /usr/lib/systemd/system/

# Enable systemd services
RUN systemctl enable bootc-upgrade.timer
RUN systemctl enable disable-wakeup.service

# Setup greetd
COPY --chmod=0644 system/etc/greetd/config.toml /etc/greetd/config.toml
RUN systemctl enable greetd.service

# Enable gnome-keyring-daemon socket activation (auto-unlock via PAM on login)
RUN systemctl --global enable gnome-keyring-daemon.socket

# Enable SSH agent via gnome-keyring
RUN sed -i '/^OnlyShowIn/d' /etc/xdg/autostart/gnome-keyring-ssh.desktop \
    && mkdir -p /usr/lib/environment.d \
    && echo 'SSH_AUTH_SOCK=${XDG_RUNTIME_DIR}/keyring/ssh' > /usr/lib/environment.d/10-ssh-agent.conf

# Validate the container
RUN bootc container lint
