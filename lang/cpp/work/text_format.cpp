// text_format: a 20000-line report formatted into one growing std::string
// with std::format_to, zero-padded and left-aligned fields included

#include "work.hpp"

#include <array>
#include <cstdint>
#include <format>
#include <iterator>
#include <string>
#include <vector>

namespace work::text_format {

namespace {

constexpr int ROWS = 20000;

constexpr std::array<const char *, 16> names = {
    "alder", "birch", "cedar", "dogwood", "elm", "fir", "ginkgo", "hazel",
    "ironwood", "juniper", "kapok", "larch", "maple", "nutmeg", "oak", "poplar",
};

struct Row {
    std::size_t name;
    std::int64_t qty;
    std::int64_t price;
};

std::vector<Row> rows;

} // namespace

void init() {
    std::uint64_t s = 0x464F524D4154ULL;
    rows.reserve(ROWS);
    for (int i = 0; i < ROWS; i++) {
        Row r;
        r.name = static_cast<std::size_t>(bench::rand(s) % 16);
        r.qty = static_cast<std::int64_t>(bench::rand(s) % 1000);
        r.price = static_cast<std::int64_t>(bench::rand(s) % 10000000);
        rows.push_back(r);
    }
}

double run() {
    std::string out;
    out.reserve(4096);
    auto it = std::back_inserter(out);
    for (std::size_t i = 0; i < rows.size(); i++) {
        const Row &r = rows[i];
        std::int64_t total = r.qty * r.price;
        std::format_to(it, "{:06} {:<10} qty={} total={}.{:02}\n", i, names[r.name], r.qty, total / 100, total % 100);
    }
    std::uint64_t h = fnv1a(FNV_BASIS, out);
    return static_cast<double>(out.size()) + static_cast<double>(h % 1000003);
}

} // namespace work::text_format
