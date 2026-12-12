// binary_trees: the benchmarks game's binary-trees at depth 12, every node its
// own allocation. a stretch tree, a long-lived tree, then many short-lived
// trees of each even depth, built bottom up, checked, and freed

#include "work.h"

#define BT_MIN_DEPTH 4
#define BT_MAX_DEPTH 12

typedef struct tnode {
    struct tnode *left;
    struct tnode *right;
} tnode;

void w_binary_trees_init(void) {}

static tnode *build(int depth) {
    tnode *n = malloc(sizeof *n);
    if (n == NULL) return NULL;
    n->left = NULL;
    n->right = NULL;
    if (depth > 0) {
        n->left = build(depth - 1);
        n->right = build(depth - 1);
    }
    return n;
}

static int64_t check(const tnode *n) {
    if (n->left == NULL) return 1;
    return 1 + check(n->left) + check(n->right);
}

static void release(tnode *n) {
    if (n->left != NULL) {
        release(n->left);
        release(n->right);
    }
    free(n);
}

static int64_t once(int depth) {
    tnode *t = build(depth);
    if (t == NULL) return -1;
    int64_t c = check(t);
    release(t);
    return c;
}

double w_binary_trees(void) {
    int64_t total = once(BT_MAX_DEPTH + 1);
    tnode *long_lived = build(BT_MAX_DEPTH);
    if (long_lived == NULL) return -1.0;
    for (int depth = BT_MIN_DEPTH; depth <= BT_MAX_DEPTH; depth += 2) {
        int64_t iterations = (int64_t)1 << (BT_MAX_DEPTH - depth + BT_MIN_DEPTH);
        int64_t sum = 0;
        for (int64_t i = 0; i < iterations; i++) sum += once(depth);
        total += sum * depth;
    }
    total += check(long_lived);
    release(long_lived);
    return (double)total;
}
