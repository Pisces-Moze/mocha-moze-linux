#!/bin/bash
set -euo pipefail
export LOCALVERSION=
profile=${1:-stable}; out=$(realpath -m "${2:-../artifacts/kernel}")
tree=$(cd "$(dirname "$0")/../.." && pwd)
case "$profile" in stable) name=stable-desktop;; native|native-runtime|native-runtime-3gb) name=native-experimental;; *) echo 'Use stable, native, native-runtime or native-runtime-3gb';exit 2;; esac
mkdir -p "$out"
cp "$tree/moze/configs/$name.config" "$out/.config"
if [[ "$profile" == native-runtime* ]]; then
 (cd "$tree"; ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- scripts/kconfig/merge_config.sh -m -O "$out" "$out/.config" moze/configs/native-runtime.fragment)
fi
if [ "$profile" = native-runtime-3gb ]; then
 "$tree/scripts/config" --file "$out/.config" -e ARM_LPAE --set-str LOCALVERSION '-moze.1-native-runtime-3gb'
fi
make -C "$tree" O="$out" ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- olddefconfig
if [ "$profile" = native-runtime-3gb ]; then
 grep -qx 'CONFIG_ARM_LPAE=y' "$out/.config" || { echo '3 GB profile requires ARM LPAE' >&2; exit 1; }
fi
# COREDUMP alone does not enable ELF userspace core files on ARM.
for option in CONFIG_BINFMT_ELF CONFIG_COREDUMP CONFIG_ELF_CORE; do
 grep -qx "$option=y" "$out/.config" || { echo "Missing core-dump prerequisite: $option" >&2; exit 1; }
done
make -C "$tree" O="$out" ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- -j"${JOBS:-4}" Image modules
make -C "$tree" O="$out" ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- INSTALL_MOD_PATH="$out/modules" INSTALL_MOD_STRIP=1 modules_install
if [[ "$profile" == native-runtime* ]]; then name=$profile; fi
dtc -I dts -O dtb -o "$out/mocha.dtb" "$tree/moze/dts/$name.dts"
mkimage -A arm -O linux -T kernel -C none -a 0x80008000 -e 0x80008000 \
 -n 'mocha moze linux 6.12.111-moze.1' -d "$out/arch/arm/boot/Image" "$out/uImage"
cp "$out/arch/arm/boot/Image" "$out/Image"
(cd "$out"; sha256sum Image uImage mocha.dtb .config > SHA256SUMS)
make -s -C "$tree" O="$out" ARCH=arm kernelrelease
