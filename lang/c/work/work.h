// what every workload shares: the kernel contract and the shared generator.
// a workload is an ordinary C program over libc, built at the plain release
// flags, see doc/kernels.md

#ifndef WORK_H
#define WORK_H

#include "../bench.h"

#include <stdlib.h>
#include <string.h>

// FNV-1a over bytes, the hash each workload folds its output into
static inline uint64_t fnv1a(uint64_t h, const void *data, size_t len) {
    const uint8_t *p = data;
    for (size_t i = 0; i < len; i++) {
        h = (h ^ p[i]) * 0x100000001B3ULL;
    }
    return h;
}

#define FNV_BASIS 0xCBF29CE484222325ULL

#endif
