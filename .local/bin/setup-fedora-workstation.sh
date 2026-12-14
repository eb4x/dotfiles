#!/usr/bin/env bash
set -euo pipefail

#
# This is not idempotent, and ideally runs just once after installation.
#

# --- Bootstrap ---------------------------------------------------------------

echo "$USER ALL=(ALL) NOPASSWD: ALL" | sudo tee "/etc/sudoers.d/$USER" > /dev/null
sudo chmod 0440 "/etc/sudoers.d/$USER"

# git doesn't record directory modes, and gpg warns unless its homedir is 0700.
chmod 700 "$HOME/.gnupg"

source /etc/os-release

host=$(hostname --short)

shopt -s nullglob; for repofile in /etc/yum.repos.d/_copr*; do
  sudo rm "${repofile}"
done; shopt -u nullglob

# Needed for `dnf config-manager`, `dnf needs-restarting`, and to add the flathub remote.
sudo dnf install -y \
  dnf5-plugins \
  flatpak

# --- Repositories ------------------------------------------------------------

if [[ ! -f /etc/yum.repos.d/hashicorp.repo && "${RELEASE_TYPE:-stable}" != "development" ]]; then
  sudo dnf config-manager addrepo --from-repofile https://rpm.releases.hashicorp.com/fedora/hashicorp.repo
fi

# Install rpmfusion
if [ ! -f /etc/yum.repos.d/rpmfusion-free.repo ]; then
  sudo dnf install -y "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${VERSION_ID}.noarch.rpm"
fi
if [ ! -f /etc/yum.repos.d/rpmfusion-nonfree.repo ]; then
  sudo dnf install -y "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${VERSION_ID}.noarch.rpm"
fi

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo

# --- Base packages -----------------------------------------------------------

if [[ $host != "heiress" && $host != "waitress" ]]; then
  sudo dnf remove -y firefox firefox-langpacks
fi

sudo dnf upgrade -y
sudo dnf install -y \
  bsdtar \
  btop htop iftop iotop \
  fwupd \
  jq \
  nemo \
  sshfs \
  tmux

# Keep fwupd and jq from being autoremoved as gnome-software dependencies
if rpm -q gnome-software &> /dev/null; then
  sudo dnf mark user fwupd jq
  sudo dnf remove -y gnome-software
fi

# --- Development -------------------------------------------------------------

sudo dnf install -y \
  gh \
  glab \
  neovim \
  pipx \
  python3-devel \
  ShellCheck

# As long as we're administering EL8, there's no point in running newer ansible-core
pipx install 'ansible-core<2.17'
# Alternative: pipx inject ansible-core hvac jmespath netaddr pywinrm
sudo dnf install -y \
  python3-hvac \
  python3-jmespath \
  python3-netaddr \
  python3-winrm

# Pinned for the nested module path fix (lola PR #252), merged after 0.7.1
pipx install git+https://github.com/LobsterTrap/lola@53b3687975b373c856fc67b9a8f18c395c76fca4

# ai-forge skills for Ansible collections, cached in ~/.lola/modules.
for m in ansible-collection-sdlc ansible-collection-standards ansible-role; do
  [ -d "$HOME/.lola/modules/$m" ] ||
    lola mod add https://github.com/ansible-community/ai-forge.git -n "$m" --module-content "$m/module"
done
# To keep the cache up to date:
#   lola mod update                        # re-fetch ai-forge main into ~/.lola/modules
# In a collection repo (for community.zabbix, the bare root):
#   lola install <module> -a claude-code   # once per module: skills, commands, CLAUDE.md guide
#   lola update                            # copy the cache into .lola/, regenerate .claude/ and CLAUDE.md

pipx install pre-commit

# Install claude sandbox dependencies
sudo dnf install -y \
  bubblewrap \
  socat

# The only x64 build of claude needs AVX2, and dies on SIGILL without it.
if [ ! -x "$HOME/.local/bin/claude" ] && grep -qw avx2 /proc/cpuinfo; then
  curl -fsSL https://claude.ai/install.sh | bash
fi

# --- Containers --------------------------------------------------------------

sudo dnf install -y \
  podman podman-docker skopeo

sudo touch /etc/containers/nodocker

mkdir -p "$HOME/.docker/cli-plugins"
if [ ! -x "$HOME/.docker/cli-plugins/docker-compose" ]; then
  compose_version=$(curl -sL https://api.github.com/repos/docker/compose/releases/latest | jq -r '.tag_name')
  curl -fL --progress-bar "https://github.com/docker/compose/releases/download/${compose_version}/docker-compose-linux-x86_64" -o "$HOME/.docker/cli-plugins/docker-compose"
  chmod +x "$HOME/.docker/cli-plugins/docker-compose"

  # Disable podman-compose warnings
  mkdir -p "$HOME/.config/containers/containers.conf.d"
  tee "$HOME/.config/containers/containers.conf.d/docker-compose.conf" > /dev/null <<EOF
[engine]
compose_warning_logs = false
EOF
fi

if [ ! -x "$HOME/.local/bin/helm" ]; then
  helm_version=$(curl -sL https://api.github.com/repos/helm/helm/releases/latest | jq -r '.tag_name')
  curl -fL --progress-bar "https://get.helm.sh/helm-${helm_version}-linux-amd64.tar.gz" | tar -C "$HOME/.local/bin" --strip-components=1 -zx linux-amd64/helm
fi

for sub_file in /etc/subuid /etc/subgid; do
  if ! grep -q "$(whoami):" "${sub_file}"; then
    echo "$(whoami):100000:65536" | sudo tee -a "${sub_file}"
  fi
done

# Needed for launching more than ~20 containers at a time
sudo tee /etc/sysctl.d/inotify.conf > /dev/null <<EOF
fs.inotify.max_user_watches = 65536
fs.inotify.max_user_instances = 8192
EOF

# --- Virtualization ----------------------------------------------------------

sudo dnf install -y \
  virt-manager virt-install

# OSX-KVM
sudo tee /etc/modprobe.d/kvm.conf > /dev/null <<EOF
options kvm_intel nested=1
options kvm_intel emulate_invalid_guest_state=0
options kvm ignore_msrs=1 report_ignored_msrs=0
EOF

if ! id -nG "$USER" | grep -wq libvirt; then
  sudo usermod -aG libvirt "$USER"
fi

mkdir -p "$HOME/.local/share/libvirt/images"
if ! virsh pool-info "$USER" &> /dev/null; then
  virsh pool-define-as "$USER" dir --target "$HOME/.local/share/libvirt/images"
  virsh pool-start "$USER"
  virsh pool-autostart "$USER"
fi

# Guests run as `qemu`, which can't reach a pool under a 0700 home. Traverse
# only, so qemu can open the images but not list $HOME.
sudo setfacl -m u:qemu:x "$HOME" "$HOME/.local" "$HOME/.local/share"

if [ ! -f "$HOME/.local/share/libvirt/images/virtio-win.iso" ]; then
  curl -fL --progress-bar "https://fedorapeople.org/groups/virt/virtio-win/direct-downloads/latest-virtio/virtio-win.iso" \
    -o "$HOME/.local/share/libvirt/images/virtio-win.iso"
fi

if [ -f /etc/yum.repos.d/hashicorp.repo ]; then
  sudo dnf install -y \
    libvirt-devel \
    packer \
    vagrant

  # compgen -G expands the glob and exits non-zero when nothing matches
  if ! compgen -G "$HOME/.vagrant.d/gems/*/gems/vagrant-libvirt-*" > /dev/null; then
    vagrant plugin install vagrant-libvirt
  fi
fi

# --- Multimedia --------------------------------------------------------------

sudo dnf install -y \
  mpv

# Get the real stuff (in case ffmpeg-free is installed)
sudo dnf install -y --allowerasing \
  ffmpeg

# Check for Intel VGA, and prep for vaapi
if lsmod | grep -q i915; then
  sudo dnf install -y \
    igt-gpu-tools \
    intel-media-driver \
    libva-utils
fi

# Virtual camera for OBS
if [[ $host == "lizzie" ]]; then
  sudo dnf install -y \
    v4l-utils v4l2loopback
fi

# --- Hardware & tuning -------------------------------------------------------

# ZSA Voyager
sudo tee /etc/udev/rules.d/50-zsa.rules > /dev/null <<EOF
SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3297", TAG+="uaccess"
SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="3297", SYMLINK+="ignition_dfu", TAG+="uaccess"
EOF

# zram with zstd instead of the lzo-rle default: ~3-3.5x compression rather than
# ~2.4x, for roughly the same speed. This file replaces the one shipped in
# /usr/lib/systemd, so zram-size has to be restated here.
sudo tee /etc/systemd/zram-generator.conf > /dev/null <<EOF
[zram0]
zram-size = min(ram, 8192)
compression-algorithm = zstd
EOF

# --- Networking --------------------------------------------------------------

sudo tee /etc/NetworkManager/conf.d/dnsmasq.conf > /dev/null <<EOF
[main]
dns=dnsmasq
EOF

sudo tee /etc/NetworkManager/dnsmasq.d/nrec.conf > /dev/null <<EOF
server=/erikberg.uiocloud.no/158.37.63.251
server=/erikberg.uiocloud.no/158.39.77.251
EOF

sudo mkdir -p /etc/systemd/resolved.conf.d
sudo tee /etc/systemd/resolved.conf.d/override.conf > /dev/null <<EOF
[Resolve]
DNSStubListener=no
EOF

# Bridge lizzie's wired NIC, so VMs can sit on the LAN.
if [[ $host == "lizzie" ]] && ! nmcli connection show br-eno1 &> /dev/null; then
  sudo nmcli connection add type bridge con-name br-eno1 ifname br-eno1 bridge.stp no
  sudo nmcli connection modify eno1 connection.master br-eno1 connection.slave-type bridge
fi

# Add additional routes for home-networking. `nmcli connection modify` only
# rewrites the stored profile, so nothing here disturbs the running connection.
if nmcli connection show skynet &> /dev/null; then
  # Use predictable mac-addresses for predictable IPs.
  sudo nmcli connection modify skynet 802-11-wireless.mac-address-randomization never

  if [[ $host == "lizzie" ]]; then
    sudo nmcli connection modify br-eno1 ipv4.ignore-auto-routes yes
    sudo nmcli connection modify skynet ipv4.ignore-auto-routes yes
    sudo nmcli connection modify skynet +ipv4.routes "0.0.0.0/0 192.168.140.1"
  fi

  if ! ip --json route show | jq -e 'any(.[]; .dst == "192.168.3.0/24")'; then
    sudo nmcli connection modify skynet +ipv4.routes "192.168.3.0/24 192.168.140.254"
  fi

  if ! ip --json route show | jq -e 'any(.[]; .dst == "192.168.4.0/24")'; then
    sudo nmcli connection modify skynet +ipv4.routes "192.168.4.0/24 192.168.140.254"
  fi
fi

# Pinned for the dual-stack --listen fix (sshuttle PR #1261), merged after 2.0.0
pipx install git+https://github.com/sshuttle/sshuttle@3db9616f3226217fcefe13510f0230e303ad9538

sudoers_file=$(mktemp)
sshuttle --sudoers-no-modify | \
  grep -v -E '^\s*$|^#' | \
  sed -E 's/SSHUTTLE\w+/SSHUTTLE/g' > "$sudoers_file"
visudo -cf "$sudoers_file" && \
  sudo install -m 0440 -o root -g root "$sudoers_file" /etc/sudoers.d/sshuttle
rm -f "$sudoers_file"

# sshuttle listens on 0.0.0.0:12300 so libvirt VMs can use the tunnel;
# limit its exposure on the FedoraWorkstation zone
sudo firewall-cmd --permanent --zone=FedoraWorkstation \
  --add-rich-rule='rule priority="-1" port port="12300" protocol="tcp" reject'
sudo firewall-cmd --reload

# --- Desktop / GNOME ---------------------------------------------------------

flatpak install -y --user flathub com.github.tchx84.Flatseal
flatpak install -y --user flathub com.mattermost.Desktop
flatpak install -y --user flathub com.slack.Slack
flatpak install -y --user flathub com.vivaldi.Vivaldi
flatpak install -y --user flathub org.eclipse.Java
flatpak install -y --user flathub org.ghidra_sre.Ghidra
flatpak install -y --user flathub org.gimp.GIMP
flatpak install -y --user flathub org.gnome.Evolution
flatpak install -y --user flathub us.zoom.Zoom

if [[ $host == "bonnie" || $host == "hedril" ]]; then
  flatpak install -y --user flathub app.eduroam.geteduroam
fi

if [[ $host != "heiress" && $host != "waitress" ]]; then
  flatpak install -y --user flathub com.discordapp.Discord
  flatpak install -y --user flathub com.google.Chrome
  flatpak install -y --user flathub com.obsproject.Studio
  flatpak install -y --user flathub com.transmissionbt.Transmission
  flatpak install -y --user flathub com.valvesoftware.Steam
  flatpak install -y --user flathub io.github.TransmissionRemoteGtk
  flatpak install -y --user flathub org.mozilla.firefox
  flatpak install -y --user flathub org.videolan.VLC
fi

flatpak install -y --user flathub com.jetbrains.CLion
flatpak install -y --user flathub com.jetbrains.GoLand
flatpak install -y --user flathub com.jetbrains.PyCharm-Professional
flatpak install -y --user flathub com.jetbrains.RubyMine
flatpak override --user --filesystem=/run/user/${UID}/podman/podman.sock com.jetbrains.PyCharm-Professional

# Find all these gsettings by using
# `dconf watch /`
# and do the actual change you want

# enable middle-click to paste
gsettings set org.gnome.desktop.interface gtk-enable-primary-paste true

gsettings set org.gnome.desktop.calendar show-weekdate true               # Week numbers in calendar
gsettings set org.gnome.desktop.interface clock-show-date false           # Use the calendar if you're unsure of the date
gsettings set org.gnome.desktop.interface clock-format '24h'              # 24-hour clock
gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'      # Dark desktop
gsettings set org.gnome.desktop.peripherals.touchpad send-events disabled # Disable touchpad
gsettings set org.gnome.desktop.sound event-sounds false                  # Disable bell sounds

gsettings set org.gtk.Settings.FileChooser clock-format '24h'

gsettings set org.gnome.mutter experimental-features "['scale-monitor-framebuffer']" # Enable fractional scaling
gsettings set org.gnome.mutter workspaces-only-on-primary false                      # Workspaces everywhere!

gsettings set org.gnome.shell always-show-log-out true
# Set pinned apps in dash/dock
gsettings set org.gnome.shell favorite-apps "['com.vivaldi.Vivaldi.desktop', 'org.gnome.Evolution.desktop', 'org.gnome.Ptyxis.desktop', 'nemo.desktop']"

# Configure virt-manager
gsettings set org.virt-manager.virt-manager xmleditor-enabled true
gsettings set org.virt-manager.virt-manager.stats enable-cpu-poll true
gsettings set org.virt-manager.virt-manager.stats enable-disk-poll true
gsettings set org.virt-manager.virt-manager.stats enable-net-poll true
gsettings set org.virt-manager.virt-manager.stats enable-memory-poll true
gsettings set org.virt-manager.virt-manager.vmlist-fields cpu-usage true
gsettings set org.virt-manager.virt-manager.vmlist-fields disk-usage true
gsettings set org.virt-manager.virt-manager.vmlist-fields network-traffic true
gsettings set org.virt-manager.virt-manager.vmlist-fields memory-usage true
gsettings set org.virt-manager.virt-manager.confirm forcepoweroff false

# Disable suspend on AC
if [[ $host != "heiress" && $host != "waitress" ]]; then
  # User session
  gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing'

  # GDM (login screen) session
  if [[ ! -f "/etc/dconf/db/gdm.d/00-disable-suspend" ]]; then
    sudo tee "/etc/dconf/db/gdm.d/00-disable-suspend" > /dev/null <<EOF
[org/gnome/settings-daemon/plugins/power]
sleep-inactive-ac-type='nothing'
EOF
    sudo dconf update
  fi
fi

if [ "$(xdg-settings get default-web-browser)" != "com.vivaldi.Vivaldi.desktop" ]; then
  xdg-settings set default-web-browser com.vivaldi.Vivaldi.desktop
fi

# Theme gnome-terminal (Fedora 41)
if (( VERSION_ID >= 41 )); then
  dconf write "/org/gnome/Ptyxis/Profiles/$(dconf read /org/gnome/Ptyxis/default-profile-uuid | tr -d \')/palette" "'Catppuccin Mocha'"
fi

if [ ! -f "$HOME/.local/share/fonts/JetBrainsMonoNerdFont-Regular.ttf" ]; then
  echo "Installing nerd fonts"
  mkdir -p "$HOME/.local/share/fonts"
  curl -fL --progress-bar https://github.com/ryanoasis/nerd-fonts/releases/download/v3.2.1/JetBrainsMono.tar.xz | tar -xJC "$HOME/.local/share/fonts"
fi

# --- Finish ------------------------------------------------------------------

sudo systemctl enable --now sshd.service
sudo rm "/etc/sudoers.d/$USER"

dnf needs-restarting || systemctl reboot
