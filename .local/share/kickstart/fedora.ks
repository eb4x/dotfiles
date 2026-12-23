#graphical --non-interactive
#text --non-interactive
#cmdline

# Keyboard layouts
keyboard --vckeymap=no --xlayouts='no'
# System language
lang en_US.UTF-8

# Run the Setup Agent on first boot
firstboot --disable

# System timezone
timezone Europe/Oslo --utc

#Root password
rootpw --lock

services --enabled=sshd

user --name=erikberg --groups=wheel,mock --password=changeme --gecos="Erik Berg"
sshkey --username=erikberg "ecdsa-sha2-nistp384 AAAAE2VjZHNhLXNoYTItbmlzdHAzODQAAAAIbmlzdHAzODQAAABhBIBDkDbOgeJHXOM9PZo2Nok5MB5AoRPndSLDIbE22mb743KFJpY4WRvDLoSUc0zTXu5yLv8lQ+8301KaBatCFaHCbEG7z4AWIv4VQEao5bu/qK6xnXwEAUmwGHddZky74A== erikberg_ecdsa"

%pre --interpreter=/usr/bin/bash
source /etc/os-release

echo "repo --name=updates" > /tmp/updates.repo
if [[ "${RELEASE_TYPE:-stable}" == "development" ]]; then
  echo "repo --name=updates-testing" >> /tmp/updates.repo
  rpmfusion_release_path="development"
  rpmfusion_update_path="updates/testing"
fi

if grep -qw inst.norpmfusion /proc/cmdline; then
  touch /tmp/rpmfusion.repo
else
  cat << EOF > /tmp/rpmfusion.repo
repo --name=rpmfusion-free            --baseurl=http://download1.rpmfusion.org/free/fedora/${rpmfusion_release_path:-releases}/${VERSION_ID}/Everything/x86_64/os/
repo --name=rpmfusion-free-updates    --baseurl=http://download1.rpmfusion.org/free/fedora/${rpmfusion_update_path:-updates}/${VERSION_ID}/x86_64/
repo --name=rpmfusion-nonfree         --baseurl=http://download1.rpmfusion.org/nonfree/fedora/${rpmfusion_release_path:-releases}/${VERSION_ID}/Everything/x86_64/os/
repo --name=rpmfusion-nonfree-updates --baseurl=http://download1.rpmfusion.org/nonfree/fedora/${rpmfusion_update_path:-updates}/${VERSION_ID}/x86_64/
EOF
fi

declare -A uuid_host=(
  [eb4ba24c-3055-11b2-a85c-af8d7e1c452d]="bonnie"
  [25922b64-21a1-3b4b-886c-70106fc66f10]="eden"
  [4c4c4544-0051-3810-8036-b9c04f5a5831]="lee"
  [30be1077-acee-47dc-ba5f-785287a8684c]="lizzie"
  [e0dc56bf-8dfe-d511-8100-001d60638836]="mj"
)

declare -A host_disks=(
  [lee]="/dev/disk/by-path/00.0-sas-exp0x500056b36789abff-phy10-lun-0"
  [lizzie]="/dev/disk/by-path/pci-0000:00:0e.0-pci-10000:e1:00.0-nvme-1 /dev/disk/by-path/pci-0000:00:0e.0-pci-10000:e2:00.0-nvme-1 /dev/disk/by-path/pci-0000:00:0e.0-pci-10000:e2:00.0-nvme-1-part1"
  [mj]="/dev/disk/by-path/pci-0000:00:1f.2-ata-1 /dev/disk/by-path/pci-0000:00:1f.2-ata-2 /dev/disk/by-path/pci-0000:00:1f.2-ata-2-part1"
)

declare -A host_args=(
  # The BIOS's ACPI tables claim the SMBus I/O range, which keeps
  # i801_smbus and gpio_ich, and with them the sensors, from loading.
  [mj]="acpi_enforce_resources=lax"
)

host="${uuid_host[$(dmidecode -s system-uuid)]:-unknown}"
disks=(${host_disks[$host]})
disk_count=$(( ${#disks[@]} - 1))
clearpart_count=$disk_count

if grep -qw inst.keephome /proc/cmdline; then
  keephome=1
  ((clearpart_count -= 1)) # If we're keeping home, we keed the partition layout on that disk
fi

echo "bootloader --append=\"mitigations=off${host_args[$host]:+ ${host_args[$host]}}\"" > /tmp/partitioning.ks
case "$host" in
  lee)
    cat << EOF >> /tmp/partitioning.ks
ignoredisk --only-use=${disks[0]}
clearpart --drives=${disks[0]} --all --initlabel
autopart
EOF
    ;;
  lizzie|mj)
    (IFS=','; echo "ignoredisk --only-use=${disks[*]:0:${disk_count}}" >> /tmp/partitioning.ks)
    (IFS=','; echo "clearpart --drives=${disks[*]:0:${clearpart_count}} --all --initlabel" >> /tmp/partitioning.ks)

    if [ -d /sys/firmware/efi ]; then
      echo "part /boot/efi --ondisk=${disks[0]} --fstype=\"efi\" --size=1024 --label=uefi --fsoptions=\"umask=0077,shortname=winnt\"" >> /tmp/partitioning.ks
    else
      echo "part biosboot --ondisk=${disks[0]} --fstype=\"biosboot\" --size=1" >> /tmp/partitioning.ks
    fi
    cat << EOF >> /tmp/partitioning.ks
part /boot --ondisk=${disks[0]} --fstype="ext4" --size=1024 --label=boot --fsoptions="defaults,discard"
part /     --ondisk=${disks[0]} --fstype="xfs"  --grow      --label=root --fsoptions="defaults,discard,noatime"
EOF
    if (( keephome )); then
      echo "part /home --onpart=${disks[2]} --fstype=\"xfs\" --grow --label=home --fsoptions=\"defaults,discard,noatime\" --noformat" >> /tmp/partitioning.ks
    else
      echo "part /home --ondisk=${disks[1]} --fstype=\"xfs\" --grow --label=home --fsoptions=\"defaults,discard,noatime\"" >> /tmp/partitioning.ks
    fi
    ;;
  *)
    cat << EOF >> /tmp/partitioning.ks
autopart
clearpart --drives=nvme0n1|sda|vda --all --initlabel
EOF
    ;;
esac

echo '%packages' > /tmp/packages.ks

case "$host" in
  eden|lee)
    cat << 'EOF' >> /tmp/packages.ks
@^server-product-environment
EOF
    ;;
#  mj) # experimental
#    cat << 'EOF' >> /tmp/packages.ks
#@^sway-desktop-environment
##@swaywm
##@swaywm-extended
##sway-config-fedora
#EOF
#    ;;
  *)
    cat << 'EOF' >> /tmp/packages.ks
@^workstation-product-environment
-nautilus
-papers-nautilus
-gnome-classic-session
-gnome-classic-session-xsession
-gnome-software
-gnome-tour
EOF
    ;;
esac

case "$host" in
  eden|lee) ;; # server editions, skip desktop package removals
  *)
    cat << 'EOF' >> /tmp/packages.ks

-libreoffice-calc
-unoconv
-PackageKit
-PackageKit-command-not-found
-firefox
-ibus-typing-booster
-localsearch
nemo
EOF
    ;;
esac

cat << 'EOF' >> /tmp/packages.ks

bash-completion
bsdtar
git-core
kernel-modules-extra
pipx
uv
EOF

if ! grep -qw inst.norpmfusion /proc/cmdline; then
  cat << 'EOF' >> /tmp/packages.ks
rpmfusion-free-release
rpmfusion-nonfree-release
EOF
fi

echo '%end' >> /tmp/packages.ks

echo "$host" > /tmp/ks-host

%end

%include /tmp/updates.repo
%include /tmp/rpmfusion.repo
%include /tmp/partitioning.ks
%include /tmp/packages.ks

%post --nochroot --interpreter=/usr/bin/bash --log=/root/ks-post-nochroot.log
if [[ "$(cat /tmp/ks-host)" =~ ^(eden|lee|lizzie)$ ]]; then
  chroot /mnt/sysimage dnf copr enable -y ngompa/bcachefs
fi
%end

%post --interpreter=/usr/bin/bash --log=/root/ks-post.log
# The GitHub CLI doubles as git's credential helper (see ~/.gitconfig).
cat << 'EOF' > /etc/yum.repos.d/gh-cli.repo
[gh-cli]
name=packages for the GitHub CLI
baseurl=https://cli.github.com/packages/rpm
enabled=1
gpgcheck=1
gpgkey=https://cli.github.com/packages/githubcli-archive-keyring.asc
EOF
rpm --import https://cli.github.com/packages/githubcli-archive-keyring.asc
dnf install -y gh

chage -d 0 erikberg
if ! grep -qw inst.keephome /proc/cmdline; then
  # A bare clone sets no fetch refspec, so there are no remote-tracking refs;
  # without them status never shows ahead/behind, and push needs explicit args.
  su - erikberg -c 'git clone --bare \
    -c remote.origin.fetch="+refs/heads/*:refs/remotes/origin/*" \
    -c branch.main.remote=origin \
    -c branch.main.merge=refs/heads/main \
    -c status.showUntrackedFiles=no \
    -c user.email=github@slipsprogrammor.no \
    https://github.com/eb4x/dotfiles.git $HOME/.dotfiles'
  su - erikberg -c 'rm $HOME/.bashrc $HOME/.bash_profile'
  su - erikberg -c 'git --git-dir=$HOME/.dotfiles --work-tree=$HOME checkout'
  # git doesn't record directory modes, and gpg warns unless its homedir is 0700.
  su - erikberg -c 'chmod 700 $HOME/.gnupg'
  # auth.json is a dummy for clean systems; keep real credentials out of git.
  su - erikberg -c 'git --git-dir=$HOME/.dotfiles --work-tree=$HOME update-index --skip-worktree .config/containers/auth.json'
  su - erikberg -c 'restorecon -R $HOME'
fi
%end

# Completion methods
#halt  # <- default
#poweroff
reboot
#shutdown
