// regex_match: Kernighan and Pike's regular expression matcher (The Practice
// of Programming, chapter 9) run with ten patterns over 4000 lines of text,
// counting the lines each pattern matches. it handles c . ^ $ and *. the lines
// are std::strings, matched through their terminated c_str as the book does

#include "work.hpp"

#include <array>
#include <cstdint>
#include <string>
#include <utility>
#include <vector>

namespace work::regex_match {

namespace {

constexpr int LINES = 4000;

constexpr std::array<const char *, 10> patterns = {
    "the", "^qu", "ing$", "re.*st", "a.*e.*o", "x.*z", "ma*n", "^st.*er$", "o.o", "q.i",
};

constexpr std::array<const char *, 20> syllables = {
    "the", "qu", "ing", "a", "e", "an", "re", "st", "o", "ma", "n", "is", "x", "z", "er", "in", "on", "i", "mo", "aan",
};

std::vector<std::string> lines;

bool matchhere(const char *re, const char *text);

bool matchstar(int c, const char *re, const char *text) {
    do {
        if (matchhere(re, text)) return true;
    } while (*text != '\0' && (*text++ == c || c == '.'));
    return false;
}

bool matchhere(const char *re, const char *text) {
    if (re[0] == '\0') return true;
    if (re[1] == '*') return matchstar(re[0], re + 2, text);
    if (re[0] == '$' && re[1] == '\0') return *text == '\0';
    if (*text != '\0' && (re[0] == '.' || re[0] == *text)) return matchhere(re + 1, text + 1);
    return false;
}

bool match(const char *re, const char *text) {
    if (re[0] == '^') return matchhere(re + 1, text);
    do {
        if (matchhere(re, text)) return true;
    } while (*text++ != '\0');
    return false;
}

} // namespace

void init() {
    std::uint64_t s = 0x5245474558ULL;
    lines.reserve(LINES);
    for (int l = 0; l < LINES; l++) {
        std::string line;
        int words = 4 + static_cast<int>(bench::rand(s) % 9);
        for (int w = 0; w < words; w++) {
            if (w > 0) line += ' ';
            int n = 1 + static_cast<int>(bench::rand(s) % 3);
            for (int k = 0; k < n; k++) line += syllables[bench::rand(s) % syllables.size()];
        }
        lines.push_back(std::move(line));
    }
}

double run() {
    std::int64_t total = 0;
    for (std::size_t p = 0; p < patterns.size(); p++) {
        std::int64_t count = 0;
        for (const std::string &line : lines) {
            if (match(patterns[p], line.c_str())) count++;
        }
        total += count * static_cast<std::int64_t>(p + 1);
    }
    return static_cast<double>(total);
}

} // namespace work::regex_match
