# SPDX-License-Identifier: GPL-2.0-only
KDIR ?= /lib/modules/$(shell uname -r)/build
KBUILD_OUTPUT ?= $(KDIR)
OUT ?= $(CURDIR)/zxc-zram-module.zip

.PHONY: all modules clean
all modules:
	KDIR="$(KDIR)" KBUILD_OUTPUT="$(KBUILD_OUTPUT)" OUT="$(OUT)" \
		bash "$(CURDIR)/build-zxc-module.sh"

clean:
	$(MAKE) -C "$(KDIR)" O="$(KBUILD_OUTPUT)" M="$(CURDIR)" clean
	rm -rf .zxc-src
