//! binary_trees: the benchmarks game's binary-trees at depth 12, every node
//! its own Box. a stretch tree, a long-lived tree, then many short-lived trees
//! of each even depth, built bottom up, checked, and dropped

const MIN_DEPTH: i64 = 4;
const MAX_DEPTH: i64 = 12;

struct Node {
    children: Option<(Box<Node>, Box<Node>)>,
}

pub fn init() {}

fn build(depth: i64) -> Box<Node> {
    if depth > 0 {
        Box::new(Node { children: Some((build(depth - 1), build(depth - 1))) })
    } else {
        Box::new(Node { children: None })
    }
}

fn check(n: &Node) -> i64 {
    match &n.children {
        None => 1,
        Some((l, r)) => 1 + check(l) + check(r),
    }
}

fn once(depth: i64) -> i64 {
    check(&build(depth))
}

pub fn run() -> f64 {
    let mut total = once(MAX_DEPTH + 1);
    let long_lived = build(MAX_DEPTH);
    let mut depth = MIN_DEPTH;
    while depth <= MAX_DEPTH {
        let iterations = 1i64 << (MAX_DEPTH - depth + MIN_DEPTH);
        let sum: i64 = (0..iterations).map(|_| once(depth)).sum();
        total += sum * depth;
        depth += 2;
    }
    total += check(&long_lived);
    total as f64
}
