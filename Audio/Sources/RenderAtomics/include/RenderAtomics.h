#pragma once
#include <stdint.h>

// Swift's own atomics need tvOS 18.
static inline uint32_t loadAcquire(const uint32_t *_Nonnull cell) { return __atomic_load_n(cell, __ATOMIC_ACQUIRE); }
static inline void storeRelease(uint32_t *_Nonnull cell, uint32_t value) { __atomic_store_n(cell, value, __ATOMIC_RELEASE); }
