// text_format: a 20000-line report formatted with fmt into one growing buffer,
// zero-padded and left-aligned fields included
package work

import "fmt"

const tfRows = 20000

var tfNames = []string{
	"alder", "birch", "cedar", "dogwood", "elm", "fir", "ginkgo", "hazel",
	"ironwood", "juniper", "kapok", "larch", "maple", "nutmeg", "oak", "poplar",
}

var (
	tfName  [tfRows]int32
	tfQty   [tfRows]int64
	tfPrice [tfRows]int64
)

func textFormatInit() {
	s := uint64(0x464F524D4154)
	for i := range tfRows {
		tfName[i] = int32(next(&s) % 16)
		tfQty[i] = int64(next(&s) % 1000)
		tfPrice[i] = int64(next(&s) % 10000000)
	}
}

func TextFormat() float64 {
	b := make([]byte, 0, 4096)
	for i := range tfRows {
		total := tfQty[i] * tfPrice[i]
		b = fmt.Appendf(b, "%06d %-10s qty=%d total=%d.%02d\n", i, tfNames[tfName[i]], tfQty[i], total/100, total%100)
	}
	h := fnv1a(fnvBasis, b)
	return float64(len(b)) + float64(h%1000003)
}
