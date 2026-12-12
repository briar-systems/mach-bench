// C reference harness
//
// runs every registered kernel and writes one machine-readable line per kernel:
//
//     <name>\t<best_ns>\t<iters>\t<checksum>\t<tol>\t<group>\t<tier>
//
// best_ns is the fastest of `reps` timed repetitions, each repetition being
// `iters` back-to-back kernel invocations. minimum rather than mean, because
// the fastest observed run is the one least polluted by scheduling noise.
//
// this is the result protocol every language speaks, doc/languages.md.

// the monotonic clock is not ISO C. on posix hosts clock_gettime needs the
// level declared here, so the build line stays a plain -std=c11. windows has
// QueryPerformanceCounter, the clock std reads on the Mach side
#if defined(_WIN32)
#define WIN32_LEAN_AND_MEAN
#include <fcntl.h>
#include <io.h>
#include <windows.h>
#elif defined(__APPLE__)
// darwin declares clock_gettime only at its full level, which a posix level lowers
#define _DARWIN_C_SOURCE
#else
#define _POSIX_C_SOURCE 200809L
#endif

#include "bench.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define DEFAULT_REPS 7

// keeps the optimiser from discarding kernel results it can prove unused
static volatile double sink;

#if defined(_WIN32)
static long long now_ns(void) {
    static LARGE_INTEGER freq;
    LARGE_INTEGER count;
    if (freq.QuadPart == 0) QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&count);
    long long sec = count.QuadPart / freq.QuadPart;
    long long rem = count.QuadPart % freq.QuadPart;
    return sec * 1000000000LL + rem * 1000000000LL / freq.QuadPart;
}
#else
static long long now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (long long)ts.tv_sec * 1000000000LL + (long long)ts.tv_nsec;
}
#endif

static long long time_kernel(kernel_fn fn, int iters, double *checksum) {
    double acc = 0.0;
    double last = 0.0;
    long long t0 = now_ns();
    for (int i = 0; i < iters; i++) {
        last = fn();
        acc += last;
    }
    long long elapsed = now_ns() - t0;
    // acc only exists to stop the optimiser discarding the calls; the reported
    // checksum is the kernel's own return value, exact rather than averaged
    sink = acc;
    *checksum = last;
    return elapsed;
}

// optional first positional argument: timed repetitions per kernel.
// lang/mach/src/bin/main.mach takes the same argument in the same position.
int main(int argc, char **argv) {
    int reps = DEFAULT_REPS;
    if (argc > 1) {
        int n = atoi(argv[1]);
        if (n >= 1) reps = n;
    }

#if defined(_WIN32)
    // the output is lf-terminated records, not text for the console to translate
    _setmode(_fileno(stdout), _O_BINARY);
#endif

    bench_data_init();

    for (int k = 0; k < kernel_count; k++) {
        double checksum = 0.0;
        long long best = 0;

        // one untimed warmup pass to fault in pages and settle the caches
        time_kernel(kernels[k].fn, kernels[k].iters, &checksum);

        for (int r = 0; r < reps; r++) {
            long long ns = time_kernel(kernels[k].fn, kernels[k].iters, &checksum);
            if (r == 0 || ns < best) best = ns;
        }

        printf("%s\t%lld\t%d\t%.17g\t%g\t%s\t%s\n", kernels[k].name, best, kernels[k].iters, checksum,
               kernels[k].tol, kernels[k].group, kernels[k].tier);
    }

    return 0;
}
