set -euo pipefail
mkdir -p /work /scratch/{upper,work}
mount -t overlay overlay -o lowerdir=/base,upperdir=/scratch/upper,workdir=/scratch/work /work
cd /work/owrt
export TOPDIR=$PWD FORCE_UNSAFE_CONFIGURE=1
export STAGING_DIR=$(echo "$PWD"/staging_dir/target-*)
export PATH="$PWD/staging_dir/host/bin:$PWD/staging_dir/hostpkg/bin:$(echo "$PWD"/staging_dir/toolchain-*)/bin:$PATH"
cp /input/p910nd-0.97.tar.bz2 dl/
for sym in p910nd luci-app-p910nd kmod-usb-printer printer-support; do sed -i "/^# CONFIG_PACKAGE_${sym} is not set$/d;/^CONFIG_PACKAGE_${sym}=/d" .config; echo "CONFIG_PACKAGE_$sym=m" >>.config; done
export ARCH=arm64 CROSS_COMPILE=aarch64-openwrt-linux-musl-
kernel=$(echo "$TOPDIR"/build_dir/target-*/linux-qualcommbe_ipq95xx/linux-6.18.52)
mkdir -p /tmp/driver
cp "$kernel/drivers/usb/class/usblp.c" /tmp/driver/
echo 'obj-m := usblp.o' > /tmp/driver/Makefile
make -C "$kernel" M=/tmp/driver modules -j4
cp /tmp/driver/usblp.ko "$kernel/drivers/usb/class/"
for dir in package/feeds/packages/p910nd package/feeds/luci/luci-app-p910nd package/system/hardware-support package/kernel/linux; do
 make -C "$dir" TOPDIR="$TOPDIR" CONFIG_USB_PRINTER=m BUILD_VARIANT= DUMP= V=s compile -j4
done
mkdir -p /input/built
find bin -type f \( -name 'printer-support-*.apk' -o -name 'p910nd-*.apk' -o -name 'luci-app-p910nd-*.apk' -o -name 'kmod-usb-printer-*.apk' \) -exec cp {} /input/built/ \;
ls -l /input/built
