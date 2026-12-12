// the contract between the C++ harness, its codegen kernels and its workloads.
// the codegen inputs and the generator mirror lang/c/bench.h, so every
// language sees bit-identical inputs

#pragma once

#include <cstdint>
#include <span>

namespace bench {

// xorshift64*, the shared generator every language implements
inline std::uint64_t rand(std::uint64_t &state) {
    std::uint64_t x = state;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    state = x;
    return x * 0x2545F4914F6CDD1DULL;
}

// a registered kernel: the same name, iters, tol, group and tier on every side
struct Kernel {
    const char *name;
    double (*run)();
    int iters;
    double tol;
    const char *group;
    const char *tier;
};

// every kernel, the codegen ones first, then the workloads
std::span<const Kernel> kernels();

// fill every input, the codegen arrays first, then each workload from its own seed
void init();

} // namespace bench
