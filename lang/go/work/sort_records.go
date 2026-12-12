// sort_records: 20000 records sorted by score, highest first, then by name,
// then by id, with slices.SortFunc. each call sorts a fresh copy
package work

import (
	"bytes"
	"cmp"
	"slices"
)

const srRows = 20000

type record struct {
	name  [16]byte
	age   int32
	id    int32
	score int64
}

var srInput []record

func sortRecordsInit() {
	s := uint64(0x534F5254)
	srInput = make([]record, srRows)
	for i := range srInput {
		l := 3 + int(next(&s)%10)
		for k := range l {
			srInput[i].name[k] = byte('a' + next(&s)%4)
		}
		srInput[i].age = int32(18 + next(&s)%80)
		srInput[i].id = int32(i)
		srInput[i].score = int64(next(&s) % 1000)
	}
}

func SortRecords() float64 {
	work := slices.Clone(srInput)
	slices.SortFunc(work, func(x, y record) int {
		if c := cmp.Compare(y.score, x.score); c != 0 {
			return c
		}
		if c := bytes.Compare(x.name[:], y.name[:]); c != 0 {
			return c
		}
		return cmp.Compare(x.id, y.id)
	})
	var total int64
	for i, r := range work {
		total += int64(i+1) * int64(r.id+r.age)
	}
	return float64(total)
}
