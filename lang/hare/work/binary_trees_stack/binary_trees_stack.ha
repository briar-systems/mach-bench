// binary_trees_stack: binary_trees with every node bumped off one pool, a mark
// taken before each tree and released after its check. hare's stdlib has no
// region allocator, so the pool is a slice of nodes, a top index, and a mark
// that is a saved top

def MIN_DEPTH: i64 = 4;
def MAX_DEPTH: i64 = 12;

// enough for the stretch tree, or the long-lived tree under the deepest short one
def POOL_NODES: size = 1z << (MAX_DEPTH + 2): size;

type node = struct {
	left: nullable *node,
	right: nullable *node,
};

type pool = struct {
	nodes: []node,
	top: size,
};

export fn init() void = void;

fn build(p: *pool, depth: i64) *node = {
	let n = &p.nodes[p.top];
	p.top += 1;
	n.left = null;
	n.right = null;
	if (depth > 0) {
		n.left = build(p, depth - 1);
		n.right = build(p, depth - 1);
	};
	return n;
};

fn check(n: *node) i64 = {
	match (n.left) {
	case null =>
		return 1;
	case let l: *node =>
		return 1 + check(l) + check(n.right as *node);
	};
};

fn once(p: *pool, depth: i64) i64 = {
	const mark = p.top;
	const c = check(build(p, depth));
	p.top = mark;
	return c;
};

export fn run() f64 = {
	let p = pool { nodes = alloc([node { left = null, right = null }...], POOL_NODES)!, top = 0 };
	defer free(p.nodes);
	let total = once(&p, MAX_DEPTH + 1);
	const long_lived = build(&p, MAX_DEPTH);
	for (let depth = MIN_DEPTH; depth <= MAX_DEPTH; depth += 2) {
		const iterations = (1u64 << (MAX_DEPTH - depth + MIN_DEPTH): u64): i64;
		let sum = 0i64;
		for (let i = 0i64; i < iterations; i += 1) sum += once(&p, depth);
		total += sum * depth;
	};
	total += check(long_lived);
	return total: f64;
};
