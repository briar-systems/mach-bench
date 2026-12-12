// text_format: a 20000-line report formatted into one growing buffer with the
// language's formatted printing, zero-padded and left-aligned fields included.
// this is std's formatting against libc's snprintf

#include "work.h"

#include <stdio.h>

#define TF_ROWS 20000

static const char *const tf_names[] = {
    "alder", "birch", "cedar", "dogwood", "elm", "fir", "ginkgo", "hazel",
    "ironwood", "juniper", "kapok", "larch", "maple", "nutmeg", "oak", "poplar",
};

static int32_t tf_name[TF_ROWS];
static int64_t tf_qty[TF_ROWS];
static int64_t tf_price[TF_ROWS];

void w_text_format_init(void) {
    uint64_t s = 0x464F524D4154ULL;
    for (int i = 0; i < TF_ROWS; i++) {
        tf_name[i] = (int32_t)(bench_rand(&s) % 16);
        tf_qty[i] = (int64_t)(bench_rand(&s) % 1000);
        tf_price[i] = (int64_t)(bench_rand(&s) % 10000000);
    }
}

typedef struct {
    char *data;
    size_t len, cap;
} buffer;

double w_text_format(void) {
    buffer b = {malloc(4096), 0, 4096};
    if (b.data == NULL) return -1.0;
    for (int i = 0; i < TF_ROWS; i++) {
        int64_t total = tf_qty[i] * tf_price[i];
        for (;;) {
            int n = snprintf(b.data + b.len, b.cap - b.len, "%06d %-10s qty=%lld total=%lld.%02lld\n", i,
                             tf_names[tf_name[i]], (long long)tf_qty[i], (long long)(total / 100),
                             (long long)(total % 100));
            if (n < 0) {
                free(b.data);
                return -1.0;
            }
            if ((size_t)n < b.cap - b.len) {
                b.len += (size_t)n;
                break;
            }
            char *grown = realloc(b.data, b.cap * 2);
            if (grown == NULL) {
                free(b.data);
                return -1.0;
            }
            b.data = grown;
            b.cap *= 2;
        }
    }
    uint64_t h = fnv1a(FNV_BASIS, b.data, b.len);
    double out = (double)b.len + (double)(h % 1000003);
    free(b.data);
    return out;
}
