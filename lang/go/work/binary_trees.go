// binary_trees: the benchmarks game's binary-trees at depth 12, every node its
// own allocation, left to the collector
package work

const (
	btMinDepth = 4
	btMaxDepth = 12
)

type tnode struct {
	left, right *tnode
}

func build(depth int) *tnode {
	n := &tnode{}
	if depth > 0 {
		n.left = build(depth - 1)
		n.right = build(depth - 1)
	}
	return n
}

func (n *tnode) check() int64 {
	if n.left == nil {
		return 1
	}
	return 1 + n.left.check() + n.right.check()
}

func BinaryTrees() float64 {
	total := build(btMaxDepth + 1).check()
	longLived := build(btMaxDepth)
	for depth := btMinDepth; depth <= btMaxDepth; depth += 2 {
		iterations := int64(1) << (btMaxDepth - depth + btMinDepth)
		var sum int64
		for range iterations {
			sum += build(depth).check()
		}
		total += sum * int64(depth)
	}
	total += longLived.check()
	return float64(total)
}
