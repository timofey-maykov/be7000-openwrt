#!/bin/bash
# Run from the Actions workspace, never cache signing keys or package outputs.
set -euo pipefail
case "$1" in
  pack)
    test -x owrt/staging_dir/host/bin/apk
    test -s owrt/tmp/.packageinfo
    tar -cf beam-sdk.tar --exclude=.git --exclude='owrt/dl' --exclude='owrt/build_dir' \
      --exclude='owrt/bin' --exclude='owrt/.ccache' --exclude='owrt/tmp/go-build' \
      --exclude='owrt/private-key.pem' --exclude='owrt/public-key.pem' \
      --exclude='owrt/key-build*' owrt shop/profile root
    du -h beam-sdk.tar
    ;;
  restore)
    tar xf beam-sdk.tar
    test -s owrt/tmp/.packageinfo
    test -x owrt/staging_dir/host/bin/apk
    mkdir -p owrt/build_dir owrt/dl
    openssl genrsa -out owrt/private-key.pem 2048
    openssl rsa -in owrt/private-key.pem -pubout -out owrt/public-key.pem
    ;;
  *) exit 2 ;;
esac
