// word_freq: the classic word count. 60000 words of text are split into
// words, lowercased, and counted in a hash table keyed by the word, then the
// table is sorted by count and then by word, and the top of the list is read

#include "work.h"

#define WF_VOCAB 4096
#define WF_WORDS 60000
#define WF_CAP (WF_WORDS * 12)
#define WF_TOP 64
#define WF_MAX_WORD 32

static char wf_text[WF_CAP];
static size_t wf_len;

void w_word_freq_init(void) {
    uint64_t s = 0x574F524446ULL;
    static char vocab[WF_VOCAB][12];
    for (int v = 0; v < WF_VOCAB; v++) {
        int len = 2 + (int)(bench_rand(&s) % 8);
        for (int k = 0; k < len; k++) vocab[v][k] = (char)('a' + bench_rand(&s) % 26);
        vocab[v][len] = '\0';
    }
    // the product of two uniform draws leans toward the front of the
    // vocabulary, so a few words are common and most are rare
    wf_len = 0;
    for (int w = 0; w < WF_WORDS; w++) {
        uint64_t r = bench_rand(&s);
        uint64_t idx = ((r & 4095) * ((r >> 20) & 4095)) >> 12;
        uint64_t cap = bench_rand(&s) % 8;
        uint64_t punct = bench_rand(&s) % 12;
        uint64_t sep = bench_rand(&s) % 10;
        const char *word = vocab[idx];
        for (int k = 0; word[k] != '\0'; k++) {
            char c = word[k];
            if (k == 0 && cap == 0) c = (char)(c - 'a' + 'A');
            wf_text[wf_len++] = c;
        }
        if (punct == 0) wf_text[wf_len++] = ',';
        if (punct == 1) wf_text[wf_len++] = '.';
        wf_text[wf_len++] = sep == 0 ? '\n' : ' ';
    }
}

typedef struct {
    char *word;
    int64_t count;
} entry;

typedef struct {
    entry *slots;
    size_t cap, len;
} table;

static int grow(table *t) {
    size_t cap = t->cap * 2;
    entry *slots = calloc(cap, sizeof *slots);
    if (slots == NULL) return 1;
    for (size_t i = 0; i < t->cap; i++) {
        if (t->slots[i].word == NULL) continue;
        size_t at = (size_t)fnv1a(FNV_BASIS, t->slots[i].word, strlen(t->slots[i].word)) & (cap - 1);
        while (slots[at].word != NULL) at = (at + 1) & (cap - 1);
        slots[at] = t->slots[i];
    }
    free(t->slots);
    t->slots = slots;
    t->cap = cap;
    return 0;
}

static int count_word(table *t, const char *word, size_t len) {
    if ((t->len + 1) * 4 > t->cap * 3 && grow(t) != 0) return 1;
    size_t at = (size_t)fnv1a(FNV_BASIS, word, len) & (t->cap - 1);
    while (t->slots[at].word != NULL) {
        if (strcmp(t->slots[at].word, word) == 0) {
            t->slots[at].count++;
            return 0;
        }
        at = (at + 1) & (t->cap - 1);
    }
    char *copy = malloc(len + 1);
    if (copy == NULL) return 1;
    memcpy(copy, word, len + 1);
    t->slots[at].word = copy;
    t->slots[at].count = 1;
    t->len++;
    return 0;
}

static int by_count(const void *a, const void *b) {
    const entry *x = a, *y = b;
    if (x->count != y->count) return x->count > y->count ? -1 : 1;
    return strcmp(x->word, y->word);
}

static void table_free(table *t) {
    for (size_t i = 0; i < t->cap; i++) free(t->slots[i].word);
    free(t->slots);
}

double w_word_freq(void) {
    table t = {calloc(1024, sizeof(entry)), 1024, 0};
    if (t.slots == NULL) return -1.0;
    char word[WF_MAX_WORD];
    size_t i = 0;
    while (i < wf_len) {
        while (i < wf_len && !((wf_text[i] >= 'a' && wf_text[i] <= 'z') || (wf_text[i] >= 'A' && wf_text[i] <= 'Z'))) i++;
        size_t n = 0;
        while (i < wf_len && ((wf_text[i] >= 'a' && wf_text[i] <= 'z') || (wf_text[i] >= 'A' && wf_text[i] <= 'Z'))) {
            char c = wf_text[i++];
            if (c <= 'Z') c = (char)(c - 'A' + 'a');
            if (n + 1 < WF_MAX_WORD) word[n++] = c;
        }
        if (n == 0) break;
        word[n] = '\0';
        if (count_word(&t, word, n) != 0) {
            table_free(&t);
            return -1.0;
        }
    }

    entry *list = malloc(t.len * sizeof *list);
    if (list == NULL) {
        table_free(&t);
        return -1.0;
    }
    size_t n = 0;
    for (size_t k = 0; k < t.cap; k++) {
        if (t.slots[k].word != NULL) list[n++] = t.slots[k];
    }
    qsort(list, n, sizeof *list, by_count);

    int64_t total = (int64_t)n;
    uint64_t h = FNV_BASIS;
    for (size_t k = 0; k < WF_TOP && k < n; k++) {
        total += list[k].count * (int64_t)(k + 1);
        h = fnv1a(h, list[k].word, strlen(list[k].word));
    }
    free(list);
    table_free(&t);
    return (double)(total + (int64_t)(h % 1000003));
}
