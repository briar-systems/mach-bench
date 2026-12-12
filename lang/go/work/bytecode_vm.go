// bytecode_vm: a stack-machine interpreter running a program that sieves the
// primes below 30000, sums them, then counts the Collatz steps of every number
// below 1000. a switch over an opcode byte
package work

const (
	vmMem     = 30000
	vmCollatz = 1000
	vmStack   = 64
	vmLocals  = 8
)

const (
	opHalt uint8 = iota
	opPush
	opLoad
	opStore
	opAdd
	opSub
	opMul
	opDiv
	opMod
	opLt
	opEq
	opJmp
	opJz
	opALoad
	opAStore
)

type insn struct {
	op  uint8
	arg int64
}

var vmCode []insn

func emit(op uint8, arg int64) int {
	vmCode = append(vmCode, insn{op, arg})
	return len(vmCode) - 1
}

func patch(at int) { vmCode[at].arg = int64(len(vmCode)) }

// locals: 0 i, 1 j, 2 sum, 3 x, 4 steps, 5 k
func bytecodeVMInit() {
	vmCode = vmCode[:0]
	emit(opPush, 2)
	emit(opStore, 0)
	loopI := len(vmCode)
	emit(opLoad, 0)
	emit(opPush, vmMem)
	emit(opLt, 0)
	toSieved := emit(opJz, 0)
	emit(opLoad, 0)
	emit(opALoad, 0)
	toPrime := emit(opJz, 0)
	toNextI := emit(opJmp, 0)
	patch(toPrime)
	emit(opLoad, 2)
	emit(opLoad, 0)
	emit(opAdd, 0)
	emit(opStore, 2)
	emit(opLoad, 0)
	emit(opLoad, 0)
	emit(opMul, 0)
	emit(opStore, 1)
	loopJ := len(vmCode)
	emit(opLoad, 1)
	emit(opPush, vmMem)
	emit(opLt, 0)
	toNextI2 := emit(opJz, 0)
	emit(opPush, 1)
	emit(opLoad, 1)
	emit(opAStore, 0)
	emit(opLoad, 1)
	emit(opLoad, 0)
	emit(opAdd, 0)
	emit(opStore, 1)
	emit(opJmp, int64(loopJ))
	patch(toNextI)
	patch(toNextI2)
	emit(opLoad, 0)
	emit(opPush, 1)
	emit(opAdd, 0)
	emit(opStore, 0)
	emit(opJmp, int64(loopI))
	patch(toSieved)
	emit(opPush, 1)
	emit(opStore, 5)
	loopK := len(vmCode)
	emit(opLoad, 5)
	emit(opPush, vmCollatz)
	emit(opLt, 0)
	toDone := emit(opJz, 0)
	emit(opLoad, 5)
	emit(opStore, 3)
	loopX := len(vmCode)
	emit(opLoad, 3)
	emit(opPush, 1)
	emit(opEq, 0)
	toStep := emit(opJz, 0)
	toNextK := emit(opJmp, 0)
	patch(toStep)
	emit(opLoad, 4)
	emit(opPush, 1)
	emit(opAdd, 0)
	emit(opStore, 4)
	emit(opLoad, 3)
	emit(opPush, 2)
	emit(opMod, 0)
	toEven := emit(opJz, 0)
	emit(opLoad, 3)
	emit(opPush, 3)
	emit(opMul, 0)
	emit(opPush, 1)
	emit(opAdd, 0)
	emit(opStore, 3)
	emit(opJmp, int64(loopX))
	patch(toEven)
	emit(opLoad, 3)
	emit(opPush, 2)
	emit(opDiv, 0)
	emit(opStore, 3)
	emit(opJmp, int64(loopX))
	patch(toNextK)
	emit(opLoad, 5)
	emit(opPush, 1)
	emit(opAdd, 0)
	emit(opStore, 5)
	emit(opJmp, int64(loopK))
	patch(toDone)
	emit(opLoad, 2)
	emit(opLoad, 4)
	emit(opAdd, 0)
	emit(opHalt, 0)
}

func b2i(b bool) int64 {
	if b {
		return 1
	}
	return 0
}

func run(code []insn, mem []int64) int64 {
	var stack [vmStack]int64
	var locals [vmLocals]int64
	sp := 0
	pc := 0
	for {
		in := &code[pc]
		pc++
		switch in.op {
		case opHalt:
			return stack[sp-1]
		case opPush:
			stack[sp] = in.arg
			sp++
		case opLoad:
			stack[sp] = locals[in.arg]
			sp++
		case opStore:
			sp--
			locals[in.arg] = stack[sp]
		case opAdd:
			sp--
			stack[sp-1] = stack[sp-1] + stack[sp]
		case opSub:
			sp--
			stack[sp-1] = stack[sp-1] - stack[sp]
		case opMul:
			sp--
			stack[sp-1] = stack[sp-1] * stack[sp]
		case opDiv:
			sp--
			stack[sp-1] = stack[sp-1] / stack[sp]
		case opMod:
			sp--
			stack[sp-1] = stack[sp-1] % stack[sp]
		case opLt:
			sp--
			stack[sp-1] = b2i(stack[sp-1] < stack[sp])
		case opEq:
			sp--
			stack[sp-1] = b2i(stack[sp-1] == stack[sp])
		case opJmp:
			pc = int(in.arg)
		case opJz:
			sp--
			if stack[sp] == 0 {
				pc = int(in.arg)
			}
		case opALoad:
			stack[sp-1] = mem[stack[sp-1]]
		case opAStore:
			sp--
			at := stack[sp]
			sp--
			mem[at] = stack[sp]
		default:
			return -1
		}
	}
}

func BytecodeVM() float64 {
	mem := make([]int64, vmMem)
	return float64(run(vmCode, mem))
}
