set -euo pipefail
mkdir -p /work /scratch/{upper,work}
mount -t overlay overlay -o lowerdir=/base,upperdir=/scratch/upper,workdir=/scratch/work /work
cd /work/owrt
export TOPDIR=$PWD FORCE_UNSAFE_CONFIGURE=1
export STAGING_DIR=$(echo "$PWD"/staging_dir/target-*)
export PATH="$PWD/staging_dir/host/bin:$PWD/staging_dir/hostpkg/bin:$(echo "$PWD"/staging_dir/toolchain-*)/bin:$PATH"
archive=usteer-2026.05.19~7532e125.tar.zst
curl -fsSL "https://sources.openwrt.org/$archive" -o "dl/$archive"
echo "7d49d3659c07bebb9c9f68953bbf074840f83de4d38b578e08672b3029506088  dl/$archive" | sha256sum -c -
sed -i '/^# CONFIG_PACKAGE_usteer is not set$/d;/^CONFIG_PACKAGE_usteer=/d' .config
echo CONFIG_PACKAGE_usteer=m >> .config
make -C package/feeds/packages/usteer TOPDIR="$TOPDIR" DUMP= V=s compile -j4
find bin -type f -name 'usteer-*.apk' -exec cp {} /input/ \;
