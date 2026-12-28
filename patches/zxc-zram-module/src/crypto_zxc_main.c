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
#include <linux/mm.h>
#include <linux/overflow.h>
#include <linux/slab.h>
#include <linux/string.h>
#include <linux/vmalloc.h>

#include "zxc.h"

#define ZXC_WORKSPACE_ALIGN 64
#define ZXC_STATIC_LEVEL_MAX 3

struct zxc_tfm_ctx {
	void *cworkspace;
	void *dworkspace;
	void *scratch;
	size_t scratch_size;
	zxc_cctx *cctx;
	zxc_dctx *dctx;
};

static int zxc_level = 3;
static int zxc_level_set(const char *value, const struct kernel_param *kp)
{
	int level;
	int ret = kstrtoint(value, 0, &level);

	if (ret)
		return ret;
	WRITE_ONCE(*(int *)kp->arg, clamp(level, 1, ZXC_STATIC_LEVEL_MAX));
	return 0;
}

static const struct kernel_param_ops zxc_level_ops = {
	.set = zxc_level_set,
	.get = param_get_int,
};

module_param_cb(zxc_level, &zxc_level_ops, &zxc_level, 0644);
MODULE_PARM_DESC(zxc_level, "ZXC compression level, clamped to 1..3 (default 3)");

static int zxc_tfm_init(struct crypto_tfm *tfm)
{
	struct zxc_tfm_ctx *ctx = crypto_tfm_ctx(tfm);
	size_t csize = zxc_static_cctx_workspace_size(PAGE_SIZE, ZXC_STATIC_LEVEL_MAX);
	size_t dsize = zxc_static_dctx_workspace_size(PAGE_SIZE);
	size_t scratch_size = zxc_compress_block_bound(PAGE_SIZE);
	size_t alloc_size;

	memset(ctx, 0, sizeof(*ctx));
	if (!csize || !dsize || !scratch_size ||
	    check_add_overflow(csize, (size_t)ZXC_WORKSPACE_ALIGN - 1, &alloc_size))
		return -EINVAL;
	ctx->cworkspace = kvzalloc(alloc_size, GFP_KERNEL);
	if (check_add_overflow(dsize, (size_t)ZXC_WORKSPACE_ALIGN - 1, &alloc_size))
		goto err;
	ctx->dworkspace = kvzalloc(alloc_size, GFP_KERNEL);
	ctx->scratch = kvmalloc(scratch_size, GFP_KERNEL);
	if (!ctx->cworkspace || !ctx->dworkspace || !ctx->scratch)
		goto err;
	ctx->scratch_size = scratch_size;
	ctx->cctx = zxc_init_static_cctx(PTR_ALIGN(ctx->cworkspace, ZXC_WORKSPACE_ALIGN),
					 csize, PAGE_SIZE, ZXC_STATIC_LEVEL_MAX);
	ctx->dctx = zxc_init_static_dctx(PTR_ALIGN(ctx->dworkspace, ZXC_WORKSPACE_ALIGN),
					 dsize, PAGE_SIZE);
	if (!ctx->cctx || !ctx->dctx)
		goto err;
	return 0;

err:
	kvfree(ctx->scratch);
	kvfree(ctx->dworkspace);
	kvfree(ctx->cworkspace);
	memset(ctx, 0, sizeof(*ctx));
	return -ENOMEM;
}

static void zxc_tfm_exit(struct crypto_tfm *tfm)
{
	struct zxc_tfm_ctx *ctx = crypto_tfm_ctx(tfm);

	kvfree(ctx->scratch);
	kvfree(ctx->dworkspace);
	kvfree(ctx->cworkspace);
}

static int zxc_coa_compress(struct crypto_tfm *tfm, const u8 *src,
			    unsigned int slen, u8 *dst, unsigned int *dlen)
{
	struct zxc_tfm_ctx *ctx = crypto_tfm_ctx(tfm);
	int64_t n;

	if (slen != PAGE_SIZE || zxc_cctx_set_param(ctx->cctx, ZXC_C_LEVEL,
						     READ_ONCE(zxc_level)) != ZXC_OK)
		return -EINVAL;
	n = zxc_compress_block(ctx->cctx, src, slen, ctx->scratch, ctx->scratch_size);
	if (n <= 0)
		return -EINVAL;
	/* zram stores any PAGE_SIZE+ result from the original source page. */
	if (n >= PAGE_SIZE) {
		*dlen = PAGE_SIZE;
		return 0;
	}
	if (n > *dlen)
		return -EINVAL;
	memcpy(dst, ctx->scratch, n);
	*dlen = (unsigned int)n;
	return 0;
}

static int zxc_coa_decompress(struct crypto_tfm *tfm, const u8 *src,
			      unsigned int slen, u8 *dst, unsigned int *dlen)
{
	struct zxc_tfm_ctx *ctx = crypto_tfm_ctx(tfm);
	int64_t n;

	if (*dlen < PAGE_SIZE)
		return -EINVAL;
	n = zxc_decompress_block_safe(ctx->dctx, src, slen, dst, *dlen);
	if (n != PAGE_SIZE)
		return -EINVAL;
	*dlen = (unsigned int)n;
	return 0;
}

static struct crypto_alg zxc_alg = {
	.cra_name		= "zxc",
	.cra_driver_name	= "zxc-generic",
	.cra_flags		= CRYPTO_ALG_TYPE_COMPRESS,
	.cra_ctxsize		= sizeof(struct zxc_tfm_ctx),
	.cra_module		= THIS_MODULE,
	.cra_init		= zxc_tfm_init,
	.cra_exit		= zxc_tfm_exit,
	.cra_u			= { .compress = {
		.coa_compress	= zxc_coa_compress,
		.coa_decompress	= zxc_coa_decompress } },
};

MODULE_ALIAS_CRYPTO("zxc");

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
