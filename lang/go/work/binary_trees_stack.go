// binary_trees_stack: binary_trees with every node bumped off one pool, a mark
// taken before each tree and released after its check. go's std has no region
// allocator, so the pool is a slice of nodes, a top index, and a mark that is
// a saved top
package work

// enough for the stretch tree, or the long-lived tree under the deepest short one
const btPoolNodes = 1 << (btMaxDepth + 2)

type snode struct {
	left, right *snode
}

type snodePool struct {
	nodes []snode
	top   int
}

func (p *snodePool) build(depth int) *snode {
	n := &p.nodes[p.top]
	p.top++
	*n = snode{}
	if depth > 0 {
		n.left = p.build(depth - 1)
		n.right = p.build(depth - 1)
	}
	return n
}

func (n *snode) check() int64 {
	if n.left == nil {
		return 1
	}
	return 1 + n.left.check() + n.right.check()
}

func (p *snodePool) once(depth int) int64 {
	mark := p.top
	c := p.build(depth).check()
	p.top = mark
	return c
}

func BinaryTreesStack() float64 {
	p := &snodePool{nodes: make([]snode, btPoolNodes)}
	total := p.once(btMaxDepth + 1)
	longLived := p.build(btMaxDepth)
	for depth := btMinDepth; depth <= btMaxDepth; depth += 2 {
		iterations := int64(1) << (btMaxDepth - depth + btMinDepth)
		var sum int64
		for range iterations {
			sum += p.once(depth)
		}
		total += sum * int64(depth)
	}
	total += longLived.check()
	return float64(total)
}
