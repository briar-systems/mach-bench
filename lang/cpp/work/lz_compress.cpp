// lz_compress: an LZ77 compressor in the style of LZ4's fast mode, a hash of
// the next four bytes finding the last place they occurred, then the matching
// decompressor, over 256 KB of text in std::vectors. the round trip is
// checked byte for byte

#include "work.hpp"

#include <algorithm>
#include <array>
#include <cstdint>
#include <cstring>
#include <string_view>
#include <vector>

namespace work::lz_compress {

namespace {

constexpr std::size_t LEN = 256 * 1024;
constexpr int HASH_BITS = 14;
constexpr std::size_t MIN_MATCH = 4;
constexpr std::size_t MAX_MATCH = MIN_MATCH + 127;
constexpr std::size_t MAX_RUN = 128;
constexpr std::size_t WINDOW = 65535;

std::vector<std::uint8_t> input;

// literal runs are a token of length - 1 below 0x80 and the bytes; a match is
// 0x80 | (length - 4) and a little-endian 16-bit distance back
void emit_literals(const std::vector<std::uint8_t> &in, std::size_t from, std::size_t to,
                   std::vector<std::uint8_t> &out) {
    while (from < to) {
        std::size_t run = std::min(to - from, MAX_RUN);
        out.push_back(static_cast<std::uint8_t>(run - 1));
        out.insert(out.end(), in.begin() + static_cast<std::ptrdiff_t>(from),
                   in.begin() + static_cast<std::ptrdiff_t>(from + run));
        from += run;
    }
}

std::vector<std::uint8_t> compress(const std::vector<std::uint8_t> &in) {
    std::vector<std::uint8_t> out;
    out.reserve(in.size() + in.size() / MAX_RUN + 16);
    std::array<std::uint32_t, 1 << HASH_BITS> head{};
    std::size_t n = in.size(), ip = 0, lit = 0;
    while (ip + MIN_MATCH <= n) {
        std::uint32_t seq = static_cast<std::uint32_t>(in[ip]) | static_cast<std::uint32_t>(in[ip + 1]) << 8 |
                            static_cast<std::uint32_t>(in[ip + 2]) << 16 | static_cast<std::uint32_t>(in[ip + 3]) << 24;
        std::uint32_t h = (seq * 2654435761u) >> (32 - HASH_BITS);
        std::size_t cand = head[h];
        head[h] = static_cast<std::uint32_t>(ip) + 1;
        if (cand != 0) {
            std::size_t c = cand - 1;
            if (ip - c <= WINDOW && std::memcmp(&in[c], &in[ip], MIN_MATCH) == 0) {
                std::size_t len = MIN_MATCH;
                while (ip + len < n && len < MAX_MATCH && in[c + len] == in[ip + len]) len++;
                emit_literals(in, lit, ip, out);
                std::size_t dist = ip - c;
                out.push_back(static_cast<std::uint8_t>(0x80 | (len - MIN_MATCH)));
                out.push_back(static_cast<std::uint8_t>(dist & 0xFF));
                out.push_back(static_cast<std::uint8_t>(dist >> 8));
                ip += len;
                lit = ip;
                continue;
            }
        }
        ip++;
    }
    emit_literals(in, lit, n, out);
    return out;
}

std::vector<std::uint8_t> decompress(const std::vector<std::uint8_t> &in, std::size_t size) {
    std::vector<std::uint8_t> out;
    out.reserve(size);
    std::size_t ip = 0;
    while (ip < in.size()) {
        std::uint8_t t = in[ip++];
        if (t < 0x80) {
            std::size_t run = static_cast<std::size_t>(t) + 1;
            out.insert(out.end(), in.begin() + static_cast<std::ptrdiff_t>(ip),
                       in.begin() + static_cast<std::ptrdiff_t>(ip + run));
            ip += run;
        } else {
            std::size_t len = static_cast<std::size_t>(t & 0x7F) + MIN_MATCH;
            std::size_t dist = static_cast<std::size_t>(in[ip]) | static_cast<std::size_t>(in[ip + 1]) << 8;
            ip += 2;
            for (std::size_t k = 0; k < len; k++) out.push_back(out[out.size() - dist]);
        }
    }
    return out;
}

} // namespace

void init() {
    std::uint64_t s = 0x4C5A3737ULL;
    std::vector<std::vector<std::uint8_t>> vocab(512);
    for (auto &word : vocab) {
        int len = 1 + static_cast<int>(bench::rand(s) % 9);
        for (int k = 0; k < len; k++) word.push_back(static_cast<std::uint8_t>('a' + bench::rand(s) % 26));
    }
    input.reserve(LEN);
    while (input.size() < LEN) {
        std::uint64_t r = bench::rand(s);
        const auto &word = vocab[((r & 511) * ((r >> 16) & 511)) >> 9];
        for (std::size_t k = 0; k < word.size() && input.size() < LEN; k++) input.push_back(word[k]);
        if (input.size() < LEN) input.push_back((r >> 40) % 16 == 0 ? '\n' : ' ');
    }
}

double run() {
    std::vector<std::uint8_t> packed = compress(input);
    std::vector<std::uint8_t> unpacked = decompress(packed, input.size());
    if (unpacked != input) return -2.0;
    std::uint64_t h =
        fnv1a(FNV_BASIS, std::string_view(reinterpret_cast<const char *>(packed.data()), packed.size()));
    return static_cast<double>(packed.size()) + static_cast<double>(h % 1000003);
}

} // namespace work::lz_compress
