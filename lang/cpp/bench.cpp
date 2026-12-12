// the C++ harness: runs every registered kernel and writes one line per kernel
// in the result protocol of doc/languages.md
//
//     <name>\t<best_ns>\t<iters>\t<checksum>\t<tol>\t<group>\t<tier>
//
// the kernels live in other translation units and the build has no LTO, so
// the timing loop cannot inline through them or hoist them out

#include "bench.hpp"

#include <chrono>
#include <cstdio>
#include <cstdlib>

#if defined(_WIN32)
#include <fcntl.h>
#include <io.h>
#endif

namespace {

constexpr int default_reps = 7;

// keeps the optimiser from discarding kernel results it can prove unused
volatile double sink;

// steady_clock is the monotonic clock: clock_gettime(CLOCK_MONOTONIC) on posix
// hosts and QueryPerformanceCounter on windows, the clocks the C harness reads
std::int64_t time_kernel(double (*run)(), int iters, double &checksum) {
    double acc = 0.0;
    double last = 0.0;
    auto t0 = std::chrono::steady_clock::now();
    for (int i = 0; i < iters; i++) {
        last = run();
        acc += last;
    }
    auto elapsed = std::chrono::steady_clock::now() - t0;
    // acc only keeps the calls alive; the checksum is the last call's own value
    sink = acc;
    checksum = last;
    return std::chrono::duration_cast<std::chrono::nanoseconds>(elapsed).count();
}

} // namespace

int main(int argc, char **argv) {
    int reps = default_reps;
    if (argc > 1) {
        int n = std::atoi(argv[1]);
        if (n >= 1) reps = n;
    }

#if defined(_WIN32)
    // the output is lf-terminated records, not text for the console to translate
    _setmode(_fileno(stdout), _O_BINARY);
#endif

    bench::init();

    for (const bench::Kernel &k : bench::kernels()) {
        double checksum = 0.0;
        // one untimed warmup pass to fault in pages and settle the caches
        time_kernel(k.run, k.iters, checksum);
        std::int64_t best = 0;
        for (int r = 0; r < reps; r++) {
            std::int64_t ns = time_kernel(k.run, k.iters, checksum);
            if (r == 0 || ns < best) best = ns;
        }
        std::printf("%s\t%lld\t%d\t%.17g\t%g\t%s\t%s\n", k.name, static_cast<long long>(best), k.iters, checksum, k.tol,
                    k.group, k.tier);
    }
    return 0;
}
