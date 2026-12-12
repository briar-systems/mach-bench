// sort_records: 20000 records sorted by score, highest first, then by name,
// then by id, with std::sort and a comparator lambda. each call sorts a fresh
// copy of the same input

#include "work.hpp"

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstring>
#include <vector>

namespace work::sort_records {

namespace {

constexpr int ROWS = 20000;

struct Record {
    std::array<char, 16> name;
    std::int32_t age;
    std::int32_t id;
    std::int64_t score;
};

std::vector<Record> input;

} // namespace

void init() {
    std::uint64_t s = 0x534F5254ULL;
    input.reserve(ROWS);
    for (int i = 0; i < ROWS; i++) {
        Record r{};
        int len = 3 + static_cast<int>(bench::rand(s) % 10);
        for (int k = 0; k < len; k++) r.name[k] = static_cast<char>('a' + bench::rand(s) % 4);
        r.age = static_cast<std::int32_t>(18 + bench::rand(s) % 80);
        r.id = i;
        r.score = static_cast<std::int64_t>(bench::rand(s) % 1000);
        input.push_back(r);
    }
}

double run() {
    std::vector<Record> rows = input;
    std::sort(rows.begin(), rows.end(), [](const Record &x, const Record &y) {
        if (x.score != y.score) return x.score > y.score;
        if (int c = std::strcmp(x.name.data(), y.name.data()); c != 0) return c < 0;
        return x.id < y.id;
    });
    std::int64_t total = 0;
    for (std::size_t i = 0; i < rows.size(); i++) total += static_cast<std::int64_t>(i + 1) * (rows[i].id + rows[i].age);
    return static_cast<double>(total);
}

} // namespace work::sort_records
