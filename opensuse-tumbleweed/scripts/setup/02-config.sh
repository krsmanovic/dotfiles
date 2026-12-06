#!/bin/bash

# vars
DESKTOP_USER=che
CREDENTIALS_DIR=/home/$DESKTOP_USER/.credentials
TEMPLATES_DIR="/home/$DESKTOP_USER/lib/templates"
BASH_LIBRARY_COMMON=/home/$DESKTOP_USER/lib/sh/common.sh
SMB_CREDENTIALS_FILE="smb"
SMB_SHARE_PATH="//smb.lan/cher"
SMB_MOUNT_DIR="/mnt/smb"
FSTAB_LINE_SMB="$SMB_SHARE_PATH    $SMB_MOUNT_DIR                cifs   credentials=$CREDENTIALS_DIR/$SMB_CREDENTIALS_FILE,nofail,noserverino 0 0"
FSTAB_LINE_GAMES="UUID=6214e21e-a726-4f65-850a-55a7b76c085c  /data/games             ext4   data=ordered                  0  2"
FSTAB_LINE_EDU="UUID=7288d909-462e-4cbf-be8d-7005ea3f18a5  /data/edu               ext4   data=ordered                  0  2"
FSTAB_LINE_BACKUP="UUID=0da89334-d5e1-4f9b-ae08-38bc6dc32fd9  /data/backup            ext4   user,data=ordered             0  2"
FSTAB_LINE_FAST="UUID=40b0200d-d760-41a0-87cb-245c2ee40cf1  /data/fast              ext4   user,data=ordered             0  2"
NETWORK_MANAGER_CONFIG_OVERRIDES_PATH="/etc/NetworkManager/conf.d/99-overrides.conf"
NETWORK_IPV6_SETTINGS="/etc/sysctl.d/90-ipv6.conf"
KDE_LOOKANDFEEL_CFG_FILE_LOGOUT="/usr/share/plasma/look-and-feel/org.kde.breeze.desktop/contents/logout/Logout.qml"
GTK_SYSTEM_SOUNDS_OPTIONS="gtk-enable-event-sounds gtk-enable-input-feedback-sounds"
GTK_SETTINGS_FILES="/home/$DESKTOP_USER/.gtkrc-2.0 /home/$DESKTOP_USER/.config/gtk-3.0/settings.ini /home/$DESKTOP_USER/.config/gtk-4.0/settings.ini"
KDE_LOGOUT_TIME_SECONDS="5"
KDE_THEME_NAME="Edna"
SNAPPER_ROOT_CONFIG="/etc/snapper/configs/root"
SNAPPER_ROOT_CONFIG_TPL="$TEMPLATES_DIR/snapper-root.conf"
SNAPPER_CLEANUP_TIMER_UNIT="/usr/lib/systemd/system/snapper-cleanup.timer"
SNAPPER_CLEANUP_TIMER_UNIT_TPL="$TEMPLATES_DIR/snapper-cleanup.timer"
SYSCTL_OVERRIDES="/etc/sysctl.d/91-ipv4.conf"
SYSCTL_OVERRIDES_TPL="$TEMPLATES_DIR/sysctl-ipv4.conf"

# setup directories
mkdir -p $CREDENTIALS_DIR || true

# load common functions
if [ -f $BASH_LIBRARY_COMMON ]; then
    source $BASH_LIBRARY_COMMON
else
    echo "Failed to load common shell library."
    exit 1
fi

# use iptables backend for firewalld and libvirt
sudo sed -i 's/^FirewallBackend=.*/FirewallBackend=iptables/' /etc/firewalld/firewalld.conf
sudo sed -i 's/^firewall_backend =.*/firewall_backend = "iptables"/' /etc/libvirt/network.conf
sudo firewall-cmd --complete-reload

# fix deafult postfix mess
log_message info "Fixing postfix default configuration..."
REAL_HOSTNAME=$(cat /etc/hostname)
sudo sed -i "s/^myhostname =.*/myhostname = $REAL_HOSTNAME/" /etc/postfix/main.cf

# set user groups
if getent group libvirt &> /dev/null; then
  sudo usermod -aG libvirt $DESKTOP_USER
fi

# start libvirtd
if systemctl list-unit-files libvirtd.service &>/dev/null; then
    sudo systemctl enable libvirtd.service
    sudo systemctl start --now libvirtd.service
fi

# set smb share
log_message info "Setting up smb..."
if [ -f $CREDENTIALS_DIR/$SMB_CREDENTIALS_FILE ]; then
    SMB_USER="$(grep username $CREDENTIALS_DIR/$SMB_CREDENTIALS_FILE | awk -F'=' '{print $2}')"
    SMB_PASSWORD="$(grep password $CREDENTIALS_DIR/$SMB_CREDENTIALS_FILE | awk -F'=' '{print $2}')"
    if [ -z "${SMB_USER}" ] || [ -z "${SMB_PASSWORD}" ]; then
        log_message err "SMB credentials file must contain both username and password values. Exiting..."
        exit 1
    fi
else
    log_message err "No SMB credentials file found. Exiting..."
    exit 1
fi
if grep --quiet "$FSTAB_LINE_SMB" /etc/fstab; then
    log_message info "SMB configuration is already present in fstab."
else
    log_message info "Adding SMB configuration to fstab..."
    sudo dd status=none oflag=append conv=notrunc of=/etc/fstab <<< "$FSTAB_LINE_SMB"
    sudo mount -a
fi
# set game disk
if grep --quiet "$FSTAB_LINE_GAMES" /etc/fstab; then
    log_message info "Gaming disk configuration is already present in fstab."
else
    log_message info "Adding Gaming disk configuration to fstab..."
    sudo dd status=none oflag=append conv=notrunc of=/etc/fstab <<< "$FSTAB_LINE_GAMES"
    sudo mount -a
fi
# set edu disk
if grep --quiet "$FSTAB_LINE_EDU" /etc/fstab; then
    log_message info "Edu partition configuration is already present in fstab."
else
    log_message info "Adding Edu partition configuration to fstab..."
    sudo dd status=none oflag=append conv=notrunc of=/etc/fstab <<< "$FSTAB_LINE_EDU"
    sudo mount -a
fi
# set backup disk
if grep --quiet "$FSTAB_LINE_BACKUP" /etc/fstab; then
    log_message info "Backup partition configuration is already present in fstab."
else
    log_message info "Adding Backup partition configuration to fstab..."
    sudo dd status=none oflag=append conv=notrunc of=/etc/fstab <<< "$FSTAB_LINE_BACKUP"
    sudo mount -a
fi
# set nvme disk
if grep --quiet "$FSTAB_LINE_FAST" /etc/fstab; then
    log_message info "NVMe (fast) partition configuration is already present in fstab."
else
    log_message info "Adding NVMe (fast) partition configuration to fstab..."
    sudo dd status=none oflag=append conv=notrunc of=/etc/fstab <<< "$FSTAB_LINE_FAST"
    sudo mount -a
fi

# network overrides
sudo dd status=none of=$NETWORK_MANAGER_CONFIG_OVERRIDES_PATH << EOF
[connectivity]
# disable connectivity checks
#interval=0
EOF
IF_IPV6_DISABLE="# explicitly disable ipv6 on all interfaces"
for interface in $(ip -brief link | cut -d ' ' -f1); do
    IF_IPV6_DISABLE="$IF_IPV6_DISABLE
net.ipv6.conf.$interface.disable_ipv6 = 1"
done
sudo dd status=none of=$NETWORK_IPV6_SETTINGS << EOF
net.ipv6.conf.all.disable_ipv6 = 1
net.ipv6.conf.default.disable_ipv6 = 1
$IF_IPV6_DISABLE
EOF
sudo dd status=none if=$SYSCTL_OVERRIDES_TPL of=$SYSCTL_OVERRIDES
sudo sysctl --system --quiet

# look and feel
if LC_ALL=en_US.UTF-8 lookandfeeltool --list | grep --quiet $KDE_THEME_NAME; then
    log_message info "Setting global KDE theme..."
    LC_ALL=en_US.UTF-8 lookandfeeltool --apply $KDE_THEME_NAME
fi
# if stat /usr/libexec/plasma-changeicons &> /dev/null; then
#     log_message info "Setting DarK icon theme..."
#     /usr/libexec/plasma-changeicons DarK-svg
# else
#     log_message err "Setting DarK icon theme failed. No Plasma changeicons tool found."
# fi
if [ -f $KDE_LOOKANDFEEL_CFG_FILE_LOGOUT ]; then
    sudo sed -Ei "s/(property real timeout\:).*/\1 $KDE_LOGOUT_TIME_SECONDS/" $KDE_LOOKANDFEEL_CFG_FILE_LOGOUT
    log_message info "KDE logout time was set to $KDE_LOGOUT_TIME_SECONDS seconds."
else
    log_message err "KDE configuration file $KDE_LOOKANDFEEL_CFG_FILE_LOGOUT could not be found..."
fi

for gtk_settings_file in $GTK_SETTINGS_FILES; do
    if [ -f "$gtk_settings_file" ]; then
        for gtk_option in $GTK_SYSTEM_SOUNDS_OPTIONS; do
            if grep --word-regexp --quiet $gtk_option "$gtk_settings_file"; then
                sed -i "s/\($gtk_option\).*/\1=false/" "$gtk_settings_file"
                log_message info "GTK option $gtk_option is updated in file $gtk_settings_file."
            else
                echo "$gtk_option=false" >> "$gtk_settings_file"
                log_message info "GTK option $gtk_option is created in file $gtk_settings_file."
            fi
        done
    else
        log_message err "$gtk_settings_file not found."
    fi
done

# fonts
# https://freetype.org/freetype2/docs/hinting/text-rendering-general.html
echo 'FREETYPE_PROPERTIES="truetype:interpreter-version=35 cff:no-stem-darkening=0 autofitter:no-stem-darkening=0"' | sudo dd status=none of=/etc/environment
sudo ln -s /usr/share/fontconfig/conf.avail/10-sub-pixel-rgb.conf /etc/fonts/conf.d/ || true
sudo ln -s /usr/share/fontconfig/conf.avail/10-autohint.conf /etc/fonts/conf.d/ || true
sudo ln -s /usr/share/fontconfig/conf.avail/11-lcdfilter-default.conf /etc/fonts/conf.d/ || true

# snapper
sudo dd status=none if=$SNAPPER_CLEANUP_TIMER_UNIT_TPL of=$SNAPPER_CLEANUP_TIMER_UNIT
sudo systemctl daemon-reload

sudo dd status=none if=$SNAPPER_ROOT_CONFIG_TPL of=$SNAPPER_ROOT_CONFIG
