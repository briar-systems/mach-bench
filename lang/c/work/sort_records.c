// sort_records: 20000 records sorted by score, highest first, then by name,
// then by id, with the library's sort and a comparator: qsort in C. each call
// sorts a fresh copy of the same input

#include "work.h"

#define SR_ROWS 20000

typedef struct {
    char name[16];
    int32_t age;
    int32_t id;
    int64_t score;
} record;

static record sr_input[SR_ROWS];
static record sr_work[SR_ROWS];

void w_sort_records_init(void) {
    uint64_t s = 0x534F5254ULL;
    for (int i = 0; i < SR_ROWS; i++) {
        memset(sr_input[i].name, 0, sizeof sr_input[i].name);
        int len = 3 + (int)(bench_rand(&s) % 10);
        for (int k = 0; k < len; k++) sr_input[i].name[k] = (char)('a' + bench_rand(&s) % 4);
        sr_input[i].age = (int32_t)(18 + bench_rand(&s) % 80);
        sr_input[i].id = i;
        sr_input[i].score = (int64_t)(bench_rand(&s) % 1000);
    }
}

static int by_score(const void *a, const void *b) {
    const record *x = a, *y = b;
    if (x->score != y->score) return x->score > y->score ? -1 : 1;
    int c = strcmp(x->name, y->name);
    if (c != 0) return c;
    return x->id < y->id ? -1 : x->id > y->id;
}

double w_sort_records(void) {
    memcpy(sr_work, sr_input, sizeof sr_work);
    qsort(sr_work, SR_ROWS, sizeof sr_work[0], by_score);
    int64_t total = 0;
    for (int i = 0; i < SR_ROWS; i++) total += (int64_t)(i + 1) * (sr_work[i].id + sr_work[i].age);
    return (double)total;
}
