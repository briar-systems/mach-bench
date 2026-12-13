// binary_trees_stack: binary_trees with every node bumped off one pool, a mark
// taken before each tree and released after its check. libc has no region
// allocator, so the pool is the one a C programmer writes: one malloc of
// nodes, a top index, and a mark that is a saved top. lang/c/work/binary_trees.c
// is the per-node program

#include "work.h"

#define BT_MIN_DEPTH 4
#define BT_MAX_DEPTH 12

// enough for the stretch tree, or the long-lived tree under the deepest short one
#define POOL_NODES ((size_t)1 << (BT_MAX_DEPTH + 2))

typedef struct snode {
    struct snode *left;
    struct snode *right;
} snode;

typedef struct {
    snode *nodes;
    size_t top;
} pool;

void w_binary_trees_stack_init(void) {}

static snode *pool_alloc(pool *p) {
    if (p->top == POOL_NODES) return NULL;
    return &p->nodes[p->top++];
}

static snode *build(pool *p, int depth) {
    snode *n = pool_alloc(p);
    if (n == NULL) return NULL;
    n->left = NULL;
    n->right = NULL;
    if (depth > 0) {
        n->left = build(p, depth - 1);
        n->right = build(p, depth - 1);
        if (n->left == NULL || n->right == NULL) return NULL;
    }
    return n;
}

static int64_t check(const snode *n) {
    if (n->left == NULL) return 1;
    return 1 + check(n->left) + check(n->right);
}

static int64_t once(pool *p, int depth) {
    size_t mark = p->top;
    snode *t = build(p, depth);
    int64_t c = t == NULL ? -1 : check(t);
    p->top = mark;
    return c;
}

double w_binary_trees_stack(void) {
    pool p = {malloc(POOL_NODES * sizeof(snode)), 0};
    if (p.nodes == NULL) return -1.0;
    int64_t total = once(&p, BT_MAX_DEPTH + 1);
    snode *long_lived = build(&p, BT_MAX_DEPTH);
    if (long_lived == NULL) {
        free(p.nodes);
        return -1.0;
    }
    for (int depth = BT_MIN_DEPTH; depth <= BT_MAX_DEPTH; depth += 2) {
        int64_t iterations = (int64_t)1 << (BT_MAX_DEPTH - depth + BT_MIN_DEPTH);
        int64_t sum = 0;
        for (int64_t i = 0; i < iterations; i++) sum += once(&p, depth);
        total += sum * depth;
    }
    total += check(long_lived);
    free(p.nodes);
    return (double)total;
}
