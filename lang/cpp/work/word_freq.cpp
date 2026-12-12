// word_freq: the classic word count. 60000 words of text are split into
// words, lowercased, and counted in a std::unordered_map keyed by the word,
// then the counts are sorted with std::sort by count and then by word, and the
// top of the list is read

#include "work.hpp"

#include <algorithm>
#include <cstdint>
#include <string>
#include <string_view>
#include <unordered_map>
#include <utility>
#include <vector>

namespace work::word_freq {

namespace {

constexpr int VOCAB = 4096;
constexpr int WORDS = 60000;
constexpr std::size_t TOP = 64;
constexpr std::size_t MAX_WORD = 32;

std::string text;

bool is_letter(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); }

} // namespace

void init() {
    std::uint64_t s = 0x574F524446ULL;
    std::vector<std::string> vocab;
    vocab.reserve(VOCAB);
    for (int v = 0; v < VOCAB; v++) {
        int len = 2 + static_cast<int>(bench::rand(s) % 8);
        std::string word;
        for (int k = 0; k < len; k++) word += static_cast<char>('a' + bench::rand(s) % 26);
        vocab.push_back(std::move(word));
    }
    // the product of two uniform draws leans toward the front of the
    // vocabulary, so a few words are common and most are rare
    text.reserve(WORDS * 12);
    for (int w = 0; w < WORDS; w++) {
        std::uint64_t r = bench::rand(s);
        std::uint64_t idx = ((r & 4095) * ((r >> 20) & 4095)) >> 12;
        std::uint64_t cap = bench::rand(s) % 8;
        std::uint64_t punct = bench::rand(s) % 12;
        std::uint64_t sep = bench::rand(s) % 10;
        const std::string &word = vocab[idx];
        for (std::size_t k = 0; k < word.size(); k++) {
            char c = word[k];
            if (k == 0 && cap == 0) c = static_cast<char>(c - 'a' + 'A');
            text += c;
        }
        if (punct == 0) text += ',';
        if (punct == 1) text += '.';
        text += sep == 0 ? '\n' : ' ';
    }
}

double run() {
    std::unordered_map<std::string, std::int64_t> counts;
    std::string word;
    std::size_t i = 0;
    while (i < text.size()) {
        while (i < text.size() && !is_letter(text[i])) i++;
        word.clear();
        while (i < text.size() && is_letter(text[i])) {
            char c = text[i++];
            if (c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
            if (word.size() + 1 < MAX_WORD) word += c;
        }
        if (word.empty()) break;
        ++counts[word];
    }

    std::vector<std::pair<std::string_view, std::int64_t>> list(counts.begin(), counts.end());
    std::sort(list.begin(), list.end(), [](const auto &a, const auto &b) {
        if (a.second != b.second) return a.second > b.second;
        return a.first < b.first;
    });

    std::int64_t total = static_cast<std::int64_t>(list.size());
    std::uint64_t h = FNV_BASIS;
    for (std::size_t k = 0; k < TOP && k < list.size(); k++) {
        total += list[k].second * static_cast<std::int64_t>(k + 1);
        h = fnv1a(h, list[k].first);
    }
    return static_cast<double>(total + static_cast<std::int64_t>(h % 1000003));
}

} // namespace work::word_freq
