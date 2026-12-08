set -euo pipefail
mkdir -p /work /scratch/{upper,work}
mount -t overlay overlay -o lowerdir=/base,upperdir=/scratch/upper,workdir=/scratch/work /work
cd /work/owrt
export TOPDIR=$PWD FORCE_UNSAFE_CONFIGURE=1
export STAGING_DIR=$(echo "$PWD"/staging_dir/target-*)
export PATH="$PWD/staging_dir/host/bin:$PWD/staging_dir/hostpkg/bin:$(echo "$PWD"/staging_dir/toolchain-*)/bin:$PATH"
cp /theme/Makefile package/luci-theme-nimbus/
cp /theme/htdocs/luci-static/nimbus/cascade.css package/luci-theme-nimbus/htdocs/luci-static/nimbus/
make -C package/luci-theme-nimbus TOPDIR="$TOPDIR" DUMP= V=s clean compile
cp bin/packages/*/base/luci-theme-nimbus-0.261208.1-r1.apk /input/
