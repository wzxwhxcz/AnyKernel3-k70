/* SPDX-License-Identifier: GPL-2.0-only */
/*
 * Kernel shim for <stdatomic.h>: clang's resource header includes
 * <sys/cdefs.h> (libc), which does not exist in a -nostdinc kernel
 * build. ZXC only needs _Atomic (compiler keyword), memory_order and
 * atomic_load/store_explicit on pointers; map those to __atomic
 * builtins, whose order constants match C11 memory_order values.
 */
#ifndef _ZXC_SHIM_STDATOMIC_H
#define _ZXC_SHIM_STDATOMIC_H

typedef enum memory_order {
	memory_order_relaxed = __ATOMIC_RELAXED,
	memory_order_consume = __ATOMIC_CONSUME,
	memory_order_acquire = __ATOMIC_ACQUIRE,
	memory_order_release = __ATOMIC_RELEASE,
	memory_order_acq_rel = __ATOMIC_ACQ_REL,
	memory_order_seq_cst = __ATOMIC_SEQ_CST
} memory_order;

/* ZXC atomics are pointers only; cast away _Atomic for __atomic
 * builtins (clang rejects _Atomic(T)* there), void* round-trips in C. */
#define atomic_load_explicit(ptr, order) \
	__atomic_load_n((void **)(ptr), (order))
#define atomic_store_explicit(ptr, val, order) \
	__atomic_store_n((void **)(ptr), (void *)(val), (order))
#define atomic_load(ptr) atomic_load_explicit((ptr), memory_order_seq_cst)
#define atomic_store(ptr, val) \
	atomic_store_explicit((ptr), (val), memory_order_seq_cst)

#endif /* _ZXC_SHIM_STDATOMIC_H */
