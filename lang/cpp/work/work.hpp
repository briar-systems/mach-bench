// the workload tier: one ordinary C++ program per file, each with an init that
// builds its input from its own seed and a run that does the whole job and
// frees what it made. see doc/kernels.md

#pragma once

#include "../bench.hpp"

#include <cstdint>
#include <string_view>

namespace work {

// the 64-bit FNV-1a offset basis
constexpr std::uint64_t FNV_BASIS = 0xCBF29CE484222325ULL;

// FNV-1a over bytes, the hash each workload folds its output into
inline std::uint64_t fnv1a(std::uint64_t h, std::string_view data) {
    for (char c : data) h = (h ^ static_cast<unsigned char>(c)) * 0x100000001B3ULL;
    return h;
}

#define WORKLOAD(name)  \
    namespace name {    \
    void init();        \
    double run();       \
    }

WORKLOAD(json_parse)
WORKLOAD(regex_match)
WORKLOAD(word_freq)
WORKLOAD(text_format)
WORKLOAD(lz_compress)
WORKLOAD(hash_map)
WORKLOAD(sort_records)
WORKLOAD(binary_trees)
WORKLOAD(binary_trees_stack)
WORKLOAD(bytecode_vm)
WORKLOAD(nbody)
WORKLOAD(ray_trace)
WORKLOAD(matrix_lu)

#undef WORKLOAD

inline void init() {
    json_parse::init();
    regex_match::init();
    word_freq::init();
    text_format::init();
    lz_compress::init();
    hash_map::init();
    sort_records::init();
    binary_trees::init();
    binary_trees_stack::init();
    bytecode_vm::init();
    nbody::init();
    ray_trace::init();
    matrix_lu::init();
}

} // namespace work
