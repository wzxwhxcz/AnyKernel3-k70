// SPDX-License-Identifier: GPL-2.0
/*
 * crypto_zxc - ZXC compression algorithm for zram, loadable module.
 *
 * Registers a crypto API "compress" algorithm named "zxc" so zram can
 * select it via /sys/block/zram0/comp_algorithm. ZXC (hellobertrand/zxc)
 * compresses slowly and decompresses fast; level is clamped to 1..3
 * because levels 6-7 peak at 12.3 KiB of kernel stack while decoding
 * peaks at 4.5 KiB at any level (upstream contrib/linux-kernel README).
 */
#include <linux/module.h>
#include <linux/crypto.h>
#include <linux/err.h>
#include <linux/kernel.h>

#include "zxc.h"

static int zxc_level = 3;
module_param(zxc_level, int, 0444);
MODULE_PARM_DESC(zxc_level, "ZXC compression level, clamped to 1..3 (default 3)");

static int zxc_coa_compress(struct crypto_tfm *tfm, const u8 *src,
			    unsigned int slen, u8 *dst, unsigned int *dlen)
{
	int level = clamp(zxc_level, 1, 3);
	int64_t n;

	if (*dlen < zxc_compress_bound(slen))
		return -ENOSPC;
	n = zxc_compress(src, slen, dst, *dlen, level);
	if (n <= 0)
		return -EINVAL;
	/* Incompressible: let zram store the page uncompressed. */
	if ((unsigned int)n >= slen)
		return -ENOSPC;
	*dlen = (unsigned int)n;
	return 0;
}

static int zxc_coa_decompress(struct crypto_tfm *tfm, const u8 *src,
			      unsigned int slen, u8 *dst, unsigned int *dlen)
{
	int64_t n = zxc_decompress(src, slen, dst, *dlen);

	if (n < 0)
		return -EINVAL;
	*dlen = (unsigned int)n;
	return 0;
}

static struct crypto_alg zxc_alg = {
	.cra_name		= "zxc",
	.cra_driver_name	= "zxc-generic",
	.cra_flags		= CRYPTO_ALG_TYPE_COMPRESS,
	.cra_ctxsize		= 0,
	.cra_module		= THIS_MODULE,
	.cra_u			= { .compress = {
		.coa_compress	= zxc_coa_compress,
		.coa_decompress	= zxc_coa_decompress } }
};

static int __init crypto_zxc_init(void)
{
	return crypto_register_alg(&zxc_alg);
}

static void __exit crypto_zxc_exit(void)
{
	crypto_unregister_alg(&zxc_alg);
}

module_init(crypto_zxc_init);
module_exit(crypto_zxc_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("baiyang-k70");
MODULE_DESCRIPTION("ZXC compression algorithm for zram (crypto API)");
