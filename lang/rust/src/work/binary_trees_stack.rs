//! binary_trees_stack: binary_trees with every node pushed onto one Vec, a
//! mark taken before each tree and released after its check. Rust's std has
//! no region allocator, so the pool is a Vec of nodes linked by index, its
//! length the mark and truncate the release

const MIN_DEPTH: i64 = 4;
const MAX_DEPTH: i64 = 12;

// enough for the stretch tree, or the long-lived tree under the deepest short one
const POOL_NODES: usize = 1 << (MAX_DEPTH + 2);

// a leaf links to LEAF on both sides
const LEAF: usize = usize::MAX;

struct Node {
    left: usize,
    right: usize,
}

pub fn init() {}

fn build(pool: &mut Vec<Node>, depth: i64) -> usize {
    let n = pool.len();
    pool.push(Node { left: LEAF, right: LEAF });
    if depth > 0 {
        let left = build(pool, depth - 1);
        let right = build(pool, depth - 1);
        pool[n] = Node { left, right };
    }
    n
}

fn check(pool: &[Node], n: usize) -> i64 {
    let node = &pool[n];
    if node.left == LEAF {
        1
    } else {
        1 + check(pool, node.left) + check(pool, node.right)
    }
}

fn once(pool: &mut Vec<Node>, depth: i64) -> i64 {
    let mark = pool.len();
    let t = build(pool, depth);
    let c = check(pool, t);
    pool.truncate(mark);
    c
}

pub fn run() -> f64 {
    let mut pool: Vec<Node> = Vec::with_capacity(POOL_NODES);
    let mut total = once(&mut pool, MAX_DEPTH + 1);
    let long_lived = build(&mut pool, MAX_DEPTH);
    let mut depth = MIN_DEPTH;
    while depth <= MAX_DEPTH {
        let iterations = 1i64 << (MAX_DEPTH - depth + MIN_DEPTH);
        let sum: i64 = (0..iterations).map(|_| once(&mut pool, depth)).sum();
        total += sum * depth;
        depth += 2;
    }
    total += check(&pool, long_lived);
    total as f64
}
