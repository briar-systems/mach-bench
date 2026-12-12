// hash_map: a map from u64 to u64 put through 40000 inserts, 80000 lookups
// that hit half the time, a third of the keys removed, the lookups again, the
// removed keys put back, and a walk over what is left. go's built-in map
package work

const (
	hmKeys    = 40000
	hmQueries = 80000
)

var (
	hmKeyList   [hmKeys]uint64
	hmQueryList [hmQueries]uint64
)

func hashMapInit() {
	s := uint64(0x484153484D4150)
	for i := range hmKeys {
		hmKeyList[i] = next(&s)
	}
	for i := range hmQueries {
		r := next(&s)
		if r&1 != 0 {
			hmQueryList[i] = hmKeyList[(r>>1)%hmKeys]
		} else {
			hmQueryList[i] = next(&s)
		}
	}
}

func HashMap() float64 {
	m := make(map[uint64]uint64)
	var total int64
	for i, k := range hmKeyList {
		m[k] = uint64(i)
	}
	for round := int64(1); round <= 2; round++ {
		var hits, sum int64
		for _, q := range hmQueryList {
			if v, ok := m[q]; ok {
				hits++
				sum += int64(v)
			}
		}
		total += hits*round + sum*(round+2)
		if round == 1 {
			for i := 0; i < hmKeys; i += 3 {
				if _, ok := m[hmKeyList[i]]; ok {
					delete(m, hmKeyList[i])
					total++
				}
			}
		}
	}
	for i := 0; i < hmKeys; i += 3 {
		m[hmKeyList[i]] = uint64(i) * 2
	}
	var left int64
	for _, v := range m {
		left += int64(v)
	}
	total += int64(len(m))*11 + left*13
	return float64(total)
}
