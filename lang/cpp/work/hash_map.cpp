// hash_map: a std::unordered_map from u64 to u64 with its default std::hash,
// put through a mix of work: 40000 inserts, 80000 lookups that hit half the
// time, a third of the keys removed, the lookups again, the removed keys put
// back, and a walk over what is left

#include "work.hpp"

#include <cstdint>
#include <unordered_map>
#include <vector>

namespace work::hash_map {

namespace {

constexpr std::size_t KEYS = 40000;
constexpr std::size_t QUERIES = 80000;

std::vector<std::uint64_t> keys;
std::vector<std::uint64_t> queries;

} // namespace

void init() {
    std::uint64_t s = 0x484153484D4150ULL;
    keys.reserve(KEYS);
    for (std::size_t i = 0; i < KEYS; i++) keys.push_back(bench::rand(s));
    queries.reserve(QUERIES);
    for (std::size_t i = 0; i < QUERIES; i++) {
        std::uint64_t r = bench::rand(s);
        queries.push_back((r & 1) != 0 ? keys[(r >> 1) % KEYS] : bench::rand(s));
    }
}

double run() {
    std::unordered_map<std::uint64_t, std::uint64_t> m;
    std::int64_t total = 0;
    for (std::size_t i = 0; i < keys.size(); i++) m.insert_or_assign(keys[i], i);
    for (std::int64_t round = 1; round <= 2; round++) {
        std::int64_t hits = 0, sum = 0;
        for (std::uint64_t q : queries) {
            if (auto it = m.find(q); it != m.end()) {
                hits++;
                sum += static_cast<std::int64_t>(it->second);
            }
        }
        total += hits * round + sum * (round + 2);
        if (round == 1) {
            for (std::size_t i = 0; i < keys.size(); i += 3) total += static_cast<std::int64_t>(m.erase(keys[i]));
        }
    }
    for (std::size_t i = 0; i < keys.size(); i += 3) m.insert_or_assign(keys[i], i * 2);
    std::int64_t left = 0;
    for (const auto &[key, value] : m) left += static_cast<std::int64_t>(value);
    total += static_cast<std::int64_t>(m.size()) * 11 + left * 13;
    return static_cast<double>(total);
}

} // namespace work::hash_map
