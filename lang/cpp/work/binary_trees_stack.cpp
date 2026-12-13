// binary_trees_stack: binary_trees with every node bumped off a
// std::pmr::monotonic_buffer_resource. pmr has no mark, so the short-lived
// trees share one resource over a fixed buffer, released after each check,
// and the long-lived tree has a resource of its own

#include "work.hpp"

#include <cstddef>
#include <cstdint>
#include <memory_resource>
#include <vector>

namespace work::binary_trees_stack {

namespace {

constexpr int MIN_DEPTH = 4;
constexpr int MAX_DEPTH = 12;

struct Node {
    Node *left;
    Node *right;
};

// enough for the stretch tree, the largest the short-lived resource holds
constexpr std::size_t SCRATCH_NODES = std::size_t{1} << (MAX_DEPTH + 2);

Node *build(std::pmr::memory_resource &r, int depth) {
    Node *n = static_cast<Node *>(r.allocate(sizeof(Node), alignof(Node)));
    n->left = nullptr;
    n->right = nullptr;
    if (depth > 0) {
        n->left = build(r, depth - 1);
        n->right = build(r, depth - 1);
    }
    return n;
}

std::int64_t check(const Node &n) {
    if (!n.left) return 1;
    return 1 + check(*n.left) + check(*n.right);
}

std::int64_t once(std::pmr::monotonic_buffer_resource &scratch, int depth) {
    std::int64_t c = check(*build(scratch, depth));
    scratch.release();
    return c;
}

} // namespace

void init() {}

double run() {
    std::vector<std::byte> buffer(SCRATCH_NODES * sizeof(Node));
    std::pmr::monotonic_buffer_resource scratch(buffer.data(), buffer.size());
    std::pmr::monotonic_buffer_resource lasting;
    std::int64_t total = once(scratch, MAX_DEPTH + 1);
    Node *long_lived = build(lasting, MAX_DEPTH);
    for (int depth = MIN_DEPTH; depth <= MAX_DEPTH; depth += 2) {
        std::int64_t iterations = std::int64_t{1} << (MAX_DEPTH - depth + MIN_DEPTH);
        std::int64_t sum = 0;
        for (std::int64_t i = 0; i < iterations; i++) sum += once(scratch, depth);
        total += sum * depth;
    }
    total += check(*long_lived);
    return static_cast<double>(total);
}

} // namespace work::binary_trees_stack
