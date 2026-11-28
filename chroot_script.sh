#!/bin/sh
echo "(chroot) [*] Started chroot script"
echo "nameserver 1.1.1.1" > /etc/resolv.conf

apk update

echo "(chroot) [*] Bootstraping base system"
apk add openrc alpine-base eudev openssh-server doas parted e2fsprogs-extra
chmod 4755 /bin/busybox /usr/bin/doas 2>/dev/null || true

rc-update add devfs sysinit
rc-update add dmesg sysinit
rc-update add mdev sysinit
rc-update add hwdrivers sysinit

rc-update add modules boot
rc-update add sysctl boot
rc-update add hostname boot
rc-update add bootmisc boot
rc-update add networking boot

rc-update add mount-ro shutdown
rc-update add killprocs shutdown
rc-update add savecache shutdown

rc-update add ntpd default
rc-update add sshd default

# Add fs resize hook (not added for now)
cat << 'EOF' > /usr/bin/alpine-aml-resizefs
#!/bin/sh
echo "[*] Alpine Linux aml-s8xx fs grow started"
parted -s /dev/mmcblk0 resizepart 2 100%
resize2fs /dev/mmcblk0p2
echo "[*] fs resize done!"
EOF
chmod +x /usr/bin/alpine-aml-resizefs

# Set password
echo "(chroot) [*] Setup users"
adduser -D -s /bin/sh alpine
echo "alpine:alpine" | chpasswd
addgroup alpine wheel
echo "permit persist :wheel" > /etc/doas.conf

# Enable uart serial login prompt (ttyAML0)
echo "ttyAML0::respawn:/sbin/getty -L ttyAML0 115200 vt100" >> /etc/inittab
echo "ttyAML0" >> /etc/securetty

echo "(chroot) [*] Setup network"
cat <<EOF > /etc/network/interfaces
auto eth0
iface eth0 inet dhcp
    udhcpc_opts -t 10 -A 5 -b
EOF

echo "(chroot) [*] Build initramfs"
apk add mkinitfs
echo 'features="ata base ide scsi usb virtio ext4 mmc"' > /etc/mkinitfs/mkinitfs.conf
mkinitfs -o /boot/initramfs $(ls "/lib/modules" | head -n 1)

# Change password for root
echo "(chroot) [*] Setting root password"
echo "root:alpine" | chpasswd

exit