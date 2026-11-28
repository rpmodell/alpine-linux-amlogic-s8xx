# Alpine Linux Image Builder for Amlogic S8XX

Build a bootable Alpine Linux image for Amlogic S8XX-based devices.

## Dependencies

Install the following packages on your build host:

- `u-boot-tools`
- `qemu-user-static` (provides `qemu-arm-static`)
- `binfmt-support` (or `binfmt`, depending on your distribution)
- `curl`
- `sfdisk` (part of `util-linux`)

## Building

Run the build script from the repository root:

```bash
./build.sh
```

### Image Information

* Root password: `alpine`
* Default user: `alpine` (password: `alpine`)
* `doas` is used instead of `sudo`

> **Security warning:** The default credentials are public. Change the root and `alpine` passwords after first boot, or set your own in the build scripts before flashing.

### Built-in Scripts

* `alpine-aml-resizefs`: Expands the rootfs partition to fill the entire disk.

### How to Flash

Replace `/dev/sdX` with your target device. Confirm the device name with `lsblk` first, since writing to the wrong disk will destroy its data.

```bash
sudo dd if=alpine-s8xx.img of=/dev/sdX bs=1M status=progress conv=fsync
```
