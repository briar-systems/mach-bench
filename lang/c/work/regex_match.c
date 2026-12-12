// regex_match: Kernighan and Pike's regular expression matcher (The Practice
// of Programming, chapter 9) run with ten patterns over 4000 lines of text,
// counting the lines each pattern matches. it handles c . ^ $ and *

#include "work.h"

#define RX_LINES 4000
#define RX_CAP (RX_LINES * 128)

static char rx_text[RX_CAP];
static int32_t rx_line[RX_LINES];

static const char *const rx_patterns[] = {
    "the", "^qu", "ing$", "re.*st", "a.*e.*o", "x.*z", "ma*n", "^st.*er$", "o.o", "q.i",
};
#define RX_PATTERNS 10

static const char *const rx_syllables[] = {
    "the", "qu", "ing", "a", "e", "an", "re", "st", "o", "ma",
    "n", "is", "x", "z", "er", "in", "on", "i", "mo", "aan",
};
#define RX_SYLLABLES 20

void w_regex_match_init(void) {
    uint64_t s = 0x5245474558ULL;
    int pos = 0;
    for (int l = 0; l < RX_LINES; l++) {
        rx_line[l] = pos;
        int words = 4 + (int)(bench_rand(&s) % 9);
        for (int w = 0; w < words; w++) {
            if (w > 0) rx_text[pos++] = ' ';
            int syllables = 1 + (int)(bench_rand(&s) % 3);
            for (int k = 0; k < syllables; k++) {
                const char *syl = rx_syllables[bench_rand(&s) % RX_SYLLABLES];
                while (*syl) rx_text[pos++] = *syl++;
            }
        }
        rx_text[pos++] = '\0';
    }
}

static int matchhere(const char *re, const char *text);

static int matchstar(int c, const char *re, const char *text) {
    do {
        if (matchhere(re, text)) return 1;
    } while (*text != '\0' && (*text++ == c || c == '.'));
    return 0;
}

static int matchhere(const char *re, const char *text) {
    if (re[0] == '\0') return 1;
    if (re[1] == '*') return matchstar(re[0], re + 2, text);
    if (re[0] == '$' && re[1] == '\0') return *text == '\0';
    if (*text != '\0' && (re[0] == '.' || re[0] == *text)) return matchhere(re + 1, text + 1);
    return 0;
}

static int match(const char *re, const char *text) {
    if (re[0] == '^') return matchhere(re + 1, text);
    do {
        if (matchhere(re, text)) return 1;
    } while (*text++ != '\0');
    return 0;
}

double w_regex_match(void) {
    int64_t total = 0;
    for (int p = 0; p < RX_PATTERNS; p++) {
        int64_t count = 0;
        for (int l = 0; l < RX_LINES; l++) {
            if (match(rx_patterns[p], &rx_text[rx_line[l]])) count++;
        }
        total += count * (p + 1);
    }
    return (double)total;
}
