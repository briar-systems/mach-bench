// binary_trees: the benchmarks game's binary-trees at depth 12, every node
// its own std::unique_ptr. a stretch tree, a long-lived tree, then many
// short-lived trees of each even depth, built bottom up, checked, and freed

#include "work.hpp"

#include <cstdint>
#include <memory>

namespace work::binary_trees {

namespace {

constexpr int MIN_DEPTH = 4;
constexpr int MAX_DEPTH = 12;

struct Node {
    std::unique_ptr<Node> left;
    std::unique_ptr<Node> right;
};

std::unique_ptr<Node> build(int depth) {
    auto n = std::make_unique<Node>();
    if (depth > 0) {
        n->left = build(depth - 1);
        n->right = build(depth - 1);
    }
    return n;
}

std::int64_t check(const Node &n) {
    if (!n.left) return 1;
    return 1 + check(*n.left) + check(*n.right);
}

std::int64_t once(int depth) { return check(*build(depth)); }

} // namespace

void init() {}

double run() {
    std::int64_t total = once(MAX_DEPTH + 1);
    std::unique_ptr<Node> long_lived = build(MAX_DEPTH);
    for (int depth = MIN_DEPTH; depth <= MAX_DEPTH; depth += 2) {
        std::int64_t iterations = std::int64_t{1} << (MAX_DEPTH - depth + MIN_DEPTH);
        std::int64_t sum = 0;
        for (std::int64_t i = 0; i < iterations; i++) sum += once(depth);
        total += sum * depth;
    }
    total += check(*long_lived);
    return static_cast<double>(total);
}

} // namespace work::binary_trees
