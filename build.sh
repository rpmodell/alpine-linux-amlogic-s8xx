#!/bin/sh

ALPINE_IMG_NAME=alpine-linux-s8xx.img
ROOTFS_DIR=build/rootfs

TOOLCHAIN_NAME="gcc-linaro-7.5.0-2019.12-x86_64_arm-linux-gnueabihf"
TOOLCHAIN_ARCHIVE="${TOOLCHAIN_NAME}.tar.xz"
TOOLCHAIN_URL="https://developer.arm.com/-/cdn-downloads/permalink/legacy-linaro-gnu-toolchains/7.5-2019.12/${TOOLCHAIN_ARCHIVE}"

KERNEL_SRC_GH="https://github.com/xdarklight/linux.git"
KERNEL_BRANCH_GH="meson-mx-integration-5.9-20201003"

KERNEL_BUILD_DIR="build/linux"
KERNEL_OUT_DIR="output_s8xx"
KERNEL_BIN_DIR="build/linux/${KERNEL_OUT_DIR}"

ROOTFS_ARCHIVE="alpine-minirootfs-3.24.4-armv7.tar.gz"
ROOTFS_SRC_URL="https://dl-cdn.alpinelinux.org/alpine/v3.24/releases/armv7/${ROOTFS_ARCHIVE}"


# *** Build script ***
mkdir dl

#Download kernel toolchain....
if [ -f "dl/${TOOLCHAIN_ARCHIVE}" ]; then
    echo "[*] Found toolchain dl/${TOOLCHAIN_ARCHIVE}"
else
    echo "[*] Downloading toolchain"
    curl ${TOOLCHAIN_URL} -o dl/${TOOLCHAIN_ARCHIVE}
    tar xf dl/${TOOLCHAIN_ARCHIVE}
fi

# Clone and cross compile the kernel
echo "[*] Clone kernel repo branch=${KERNEL_BRANCH_GH}"
if [ ! -d "${KERNEL_BUILD_DIR}" ]; then
    git clone --depth=1 -b ${KERNEL_BRANCH_GH} ${KERNEL_SRC_GH} ${KERNEL_BUILD_DIR}
fi

rm -rf ${KERNEL_BIN_DIR}
mkdir ${KERNEL_BIN_DIR}

# Kernel compilation (requires uboot-tools) to build the uImage
# the uImage is placed in arch/arm/boot/uImage
pwd_pre=$(pwd)

cp config.default ${KERNEL_BUILD_DIR}/.config
export PATH=$PATH:$(pwd)/${TOOLCHAIN_NAME}/bin
cd ${KERNEL_BUILD_DIR}
echo "${PATH}"
make -j$(nproc) ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- LOADADDR=0x00208000 uImage modules

make ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- INSTALL_MOD_PATH=./${KERNEL_OUT_DIR} INSTALL_PATH=$(pwd)/${KERNEL_OUT_DIR} install modules_install

cp arch/arm/boot/uImage ./${KERNEL_OUT_DIR}/
cd ${pwd_pre}

if [ ! -f ${ALPINE_IMG_NAME} ]; then
    truncate -s 2G ${ALPINE_IMG_NAME}
    sfdisk ${ALPINE_IMG_NAME} <<EOF
    label: dos
    size=256M, type=e, bootable
    type=83
EOF
fi

mkdir -p ${ROOTFS_DIR}

# 2. Attach loop device, format partitions, and mount on host
LOOP_DEV=$(sudo losetup --find --show --partscan ${ALPINE_IMG_NAME})
sudo mkfs.fat -F 16 -n BOOT "${LOOP_DEV}p1"
sudo mkfs.ext4 -L ROOTFS -E resize=64G "${LOOP_DEV}p2"

sudo mount "${LOOP_DEV}p2" ${ROOTFS_DIR}

sudo mkdir -p ${ROOTFS_DIR}/boot
sudo mount "${LOOP_DEV}p1" ${ROOTFS_DIR}/boot

#Download the minirootfs
if [ -f "dl/${ROOTFS_ARCHIVE}" ]; then
    echo "[*] Found rootfs archive dl/${ROOTFS_ARCHIVE}"
else
    echo "[*] Downloading rootfs"
    curl ${ROOTFS_SRC_URL} -o dl/${ROOTFS_ARCHIVE}
fi

# Extract the rootfs into target dir
echo "[*] Extracting rootfs..."
sudo tar -C ${ROOTFS_DIR}/ -xpf dl/${ROOTFS_ARCHIVE}

sudo mkdir ${ROOTFS_DIR}/lib/modules/
sudo cp -r ${KERNEL_BIN_DIR}/lib/modules/* ${ROOTFS_DIR}/lib/modules/

# chroot add packages, make the initramfs, do hooks, such as tty yadayada
sudo mount --bind /dev  "${ROOTFS_DIR}/dev"
sudo mount --bind /dev/pts "${ROOTFS_DIR}/dev/pts"
sudo mount -t proc /proc "${ROOTFS_DIR}/proc"
sudo mount -t sysfs /sys "${ROOTFS_DIR}/sys"

sudo cp $(pwd)/chroot_script.sh ${ROOTFS_DIR}/
sudo chmod +x ${ROOTFS_DIR}/chroot_script.sh

sudo chroot ${ROOTFS_DIR} /chroot_script.sh
sudo rm ${ROOTFS_DIR}/chroot_script.sh

echo "[*] Preparing the boot partition..."
sudo mkimage -A arm -O linux -T ramdisk -C none -n uInitrd -d ${ROOTFS_DIR}/boot/initramfs ${ROOTFS_DIR}/boot/uInitrd
sudo cp ${KERNEL_BIN_DIR}/uImage ${ROOTFS_DIR}/boot/
sudo cp -R ./bootfiles/* ${ROOTFS_DIR}/boot/

echo "[*] Cleanup"
sudo umount -l "${ROOTFS_DIR}/dev/pts"
sudo umount -l "${ROOTFS_DIR}/dev"
sudo umount -l "${ROOTFS_DIR}/proc"
sudo umount -l "${ROOTFS_DIR}/sys"

sudo umount "${ROOTFS_DIR}/boot"
sudo umount "${ROOTFS_DIR}"

sudo losetup -d ${LOOP_DEV}

echo "[*] Successfully generated Alpine Linux aml-s8xx image $(pwd)/${ALPINE_IMG_NAME}"