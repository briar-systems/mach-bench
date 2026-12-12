// hash_map: a hash table from u64 to u64 put through a mix of work: 40000
// inserts, 80000 lookups that hit half the time, a third of the keys removed,
// the lookups again, the removed keys put back, and a walk over what is left.
// C has no hash table in its library, so this is the open-addressing table a
// C programmer writes: linear probing, tombstones, a power-of-two capacity

#include "work.h"

#define HM_KEYS 40000
#define HM_QUERIES 80000

static uint64_t hm_keys[HM_KEYS];
static uint64_t hm_queries[HM_QUERIES];

void w_hash_map_init(void) {
    uint64_t s = 0x484153484D4150ULL;
    for (int i = 0; i < HM_KEYS; i++) hm_keys[i] = bench_rand(&s);
    for (int i = 0; i < HM_QUERIES; i++) {
        uint64_t r = bench_rand(&s);
        hm_queries[i] = (r & 1) != 0 ? hm_keys[(r >> 1) % HM_KEYS] : bench_rand(&s);
    }
}

enum { EMPTY, FULL, DELETED };

typedef struct {
    uint64_t key;
    uint64_t value;
    uint8_t state;
} slot;

typedef struct {
    slot *slots;
    size_t cap, len, deleted;
} map;

static uint64_t mix(uint64_t x) {
    x ^= x >> 33;
    x *= 0xFF51AFD7ED558CCDULL;
    x ^= x >> 33;
    x *= 0xC4CEB9FE1A85EC53ULL;
    x ^= x >> 33;
    return x;
}

static int rehash(map *m, size_t cap) {
    slot *slots = calloc(cap, sizeof *slots);
    if (slots == NULL) return 1;
    for (size_t i = 0; i < m->cap; i++) {
        if (m->slots[i].state != FULL) continue;
        size_t at = (size_t)mix(m->slots[i].key) & (cap - 1);
        while (slots[at].state == FULL) at = (at + 1) & (cap - 1);
        slots[at] = m->slots[i];
    }
    free(m->slots);
    m->slots = slots;
    m->cap = cap;
    m->deleted = 0;
    return 0;
}

static int put(map *m, uint64_t key, uint64_t value) {
    if ((m->len + m->deleted + 1) * 8 > m->cap * 7) {
        size_t cap = (m->len + 1) * 2 > m->cap ? m->cap * 2 : m->cap;
        if (rehash(m, cap) != 0) return 1;
    }
    size_t at = (size_t)mix(key) & (m->cap - 1);
    size_t tomb = SIZE_MAX;
    while (m->slots[at].state != EMPTY) {
        if (m->slots[at].state == FULL && m->slots[at].key == key) {
            m->slots[at].value = value;
            return 0;
        }
        if (m->slots[at].state == DELETED && tomb == SIZE_MAX) tomb = at;
        at = (at + 1) & (m->cap - 1);
    }
    if (tomb != SIZE_MAX) {
        at = tomb;
        m->deleted--;
    }
    m->slots[at].key = key;
    m->slots[at].value = value;
    m->slots[at].state = FULL;
    m->len++;
    return 0;
}

static slot *find(map *m, uint64_t key) {
    size_t at = (size_t)mix(key) & (m->cap - 1);
    while (m->slots[at].state != EMPTY) {
        if (m->slots[at].state == FULL && m->slots[at].key == key) return &m->slots[at];
        at = (at + 1) & (m->cap - 1);
    }
    return NULL;
}

static int del(map *m, uint64_t key) {
    slot *s = find(m, key);
    if (s == NULL) return 0;
    s->state = DELETED;
    m->len--;
    m->deleted++;
    return 1;
}

double w_hash_map(void) {
    map m = {calloc(16, sizeof(slot)), 16, 0, 0};
    if (m.slots == NULL) return -1.0;
    int64_t total = 0;
    for (int i = 0; i < HM_KEYS; i++) {
        if (put(&m, hm_keys[i], (uint64_t)i) != 0) {
            free(m.slots);
            return -1.0;
        }
    }
    for (int round = 1; round <= 2; round++) {
        int64_t hits = 0, sum = 0;
        for (int i = 0; i < HM_QUERIES; i++) {
            slot *s = find(&m, hm_queries[i]);
            if (s != NULL) {
                hits++;
                sum += (int64_t)s->value;
            }
        }
        total += hits * round + sum * (round + 2);
        if (round == 1) {
            for (int i = 0; i < HM_KEYS; i += 3) total += del(&m, hm_keys[i]);
        }
    }
    for (int i = 0; i < HM_KEYS; i += 3) {
        if (put(&m, hm_keys[i], (uint64_t)i * 2) != 0) {
            free(m.slots);
            return -1.0;
        }
    }
    int64_t left = 0;
    for (size_t i = 0; i < m.cap; i++) {
        if (m.slots[i].state == FULL) left += (int64_t)m.slots[i].value;
    }
    total += (int64_t)m.len * 11 + left * 13;
    free(m.slots);
    return (double)total;
}
