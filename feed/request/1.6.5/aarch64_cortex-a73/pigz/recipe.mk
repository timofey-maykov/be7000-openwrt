# Restricted adapter for the pinned, reviewed single-binary OpenWrt recipes.
TOPDIR := /tmp/adapter
INCLUDE_DIR := $(TOPDIR)
BUILD_DIR := /tmp
TARGET_CFLAGS := -O2 -mcpu=cortex-a73
TARGET_LDFLAGS := -static
INSTALL_BIN := install -m755
INSTALL_DIR := mkdir -p
LN := ln -sf
PKG_INSTALL_DIR := /tmp/src
include /tmp/recipe/Makefile
PKG_BUILD_DIR := /tmp/src

compile:
	$(MAKE) -C /tmp/src -j2 CFLAGS="$(TARGET_CFLAGS)" LDFLAGS="-static" $(MAKE_FLAGS) $(TARGET)
stage:
	$(call Package/$(NAME)/install,/tmp/stage)
hash:
	@echo $(PKG_HASH)
