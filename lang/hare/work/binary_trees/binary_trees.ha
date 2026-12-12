// binary_trees: the benchmarks game's binary-trees at depth 12, every node its
// own alloc. a stretch tree, a long-lived tree, then many short-lived trees of
// each even depth, built bottom up, checked, and freed

def MIN_DEPTH: i64 = 4;
def MAX_DEPTH: i64 = 12;

type node = struct {
	left: nullable *node,
	right: nullable *node,
};

export fn init() void = void;

fn build(depth: i64) *node = {
	if (depth > 0) {
		return alloc(node { left = build(depth - 1), right = build(depth - 1) })!;
	};
	return alloc(node { left = null, right = null })!;
};

fn check(n: *node) i64 = {
	match (n.left) {
	case null =>
		return 1;
	case let l: *node =>
		return 1 + check(l) + check(n.right as *node);
	};
};

fn release(n: *node) void = {
	match (n.left) {
	case null => void;
	case let l: *node =>
		release(l);
		release(n.right as *node);
	};
	free(n);
};

fn once(depth: i64) i64 = {
	const t = build(depth);
	const c = check(t);
	release(t);
	return c;
};

export fn run() f64 = {
	let total = once(MAX_DEPTH + 1);
	const long_lived = build(MAX_DEPTH);
	for (let depth = MIN_DEPTH; depth <= MAX_DEPTH; depth += 2) {
		const iterations = (1u64 << (MAX_DEPTH - depth + MIN_DEPTH): u64): i64;
		let sum = 0i64;
		for (let i = 0i64; i < iterations; i += 1) sum += once(depth);
		total += sum * depth;
	};
	total += check(long_lived);
	release(long_lived);
	return total: f64;
};
