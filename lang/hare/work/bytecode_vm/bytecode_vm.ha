// bytecode_vm: a stack-machine interpreter running a program that sieves the
// primes below 30000, sums them, then counts the Collatz steps of every number
// below 1000. an instruction is an enum opcode and its operand, dispatched
// with a switch

def VM_MEM: size = 30000;
def VM_COLLATZ: i64 = 1000;
def VM_STACK: size = 64;
def VM_LOCALS: size = 8;

type op = enum u8 {
	HALT,
	PUSH,
	LOAD,
	STORE,
	ADD,
	SUB,
	MUL,
	DIV,
	MOD,
	LT,
	EQ,
	JMP,
	JZ,
	ALOAD,
	ASTORE,
};

type insn = struct {
	op: op,
	arg: i64,
};

let code: []insn = [];

fn emit(o: op, arg: i64 = 0) size = {
	append(code, insn { op = o, arg = arg })!;
	return len(code) - 1;
};

fn here() i64 = len(code): i64;

// point a jump at the next instruction emitted
fn patch(at: size) void = {
	code[at].arg = len(code): i64;
};

// locals: 0 i, 1 j, 2 sum, 3 x, 4 steps, 5 k
export fn init() void = {
	emit(op::PUSH, 2);
	emit(op::STORE, 0);
	const loop_i = here();
	emit(op::LOAD, 0);
	emit(op::PUSH, VM_MEM: i64);
	emit(op::LT);
	const to_sieved = emit(op::JZ);
	emit(op::LOAD, 0);
	emit(op::ALOAD);
	const to_prime = emit(op::JZ);
	const to_next_i = emit(op::JMP);
	patch(to_prime);
	emit(op::LOAD, 2);
	emit(op::LOAD, 0);
	emit(op::ADD);
	emit(op::STORE, 2);
	emit(op::LOAD, 0);
	emit(op::LOAD, 0);
	emit(op::MUL);
	emit(op::STORE, 1);
	const loop_j = here();
	emit(op::LOAD, 1);
	emit(op::PUSH, VM_MEM: i64);
	emit(op::LT);
	const to_next_i2 = emit(op::JZ);
	emit(op::PUSH, 1);
	emit(op::LOAD, 1);
	emit(op::ASTORE);
	emit(op::LOAD, 1);
	emit(op::LOAD, 0);
	emit(op::ADD);
	emit(op::STORE, 1);
	emit(op::JMP, loop_j);
	patch(to_next_i);
	patch(to_next_i2);
	emit(op::LOAD, 0);
	emit(op::PUSH, 1);
	emit(op::ADD);
	emit(op::STORE, 0);
	emit(op::JMP, loop_i);
	patch(to_sieved);
	emit(op::PUSH, 1);
	emit(op::STORE, 5);
	const loop_k = here();
	emit(op::LOAD, 5);
	emit(op::PUSH, VM_COLLATZ);
	emit(op::LT);
	const to_done = emit(op::JZ);
	emit(op::LOAD, 5);
	emit(op::STORE, 3);
	const loop_x = here();
	emit(op::LOAD, 3);
	emit(op::PUSH, 1);
	emit(op::EQ);
	const to_step = emit(op::JZ);
	const to_next_k = emit(op::JMP);
	patch(to_step);
	emit(op::LOAD, 4);
	emit(op::PUSH, 1);
	emit(op::ADD);
	emit(op::STORE, 4);
	emit(op::LOAD, 3);
	emit(op::PUSH, 2);
	emit(op::MOD);
	const to_even = emit(op::JZ);
	emit(op::LOAD, 3);
	emit(op::PUSH, 3);
	emit(op::MUL);
	emit(op::PUSH, 1);
	emit(op::ADD);
	emit(op::STORE, 3);
	emit(op::JMP, loop_x);
	patch(to_even);
	emit(op::LOAD, 3);
	emit(op::PUSH, 2);
	emit(op::DIV);
	emit(op::STORE, 3);
	emit(op::JMP, loop_x);
	patch(to_next_k);
	emit(op::LOAD, 5);
	emit(op::PUSH, 1);
	emit(op::ADD);
	emit(op::STORE, 5);
	emit(op::JMP, loop_k);
	patch(to_done);
	emit(op::LOAD, 2);
	emit(op::LOAD, 4);
	emit(op::ADD);
	emit(op::HALT);
};

fn execute(code: []insn, mem: []i64) i64 = {
	let stack: [VM_STACK]i64 = [0...];
	let locals: [VM_LOCALS]i64 = [0...];
	let sp = 0z;
	let pc = 0z;
	for (true) {
		const in = code[pc];
		pc += 1;
		switch (in.op) {
		case op::HALT =>
			return stack[sp - 1];
		case op::PUSH =>
			stack[sp] = in.arg;
			sp += 1;
		case op::LOAD =>
			stack[sp] = locals[in.arg];
			sp += 1;
		case op::STORE =>
			sp -= 1;
			locals[in.arg] = stack[sp];
		case op::ADD =>
			sp -= 1;
			stack[sp - 1] = stack[sp - 1] + stack[sp];
		case op::SUB =>
			sp -= 1;
			stack[sp - 1] = stack[sp - 1] - stack[sp];
		case op::MUL =>
			sp -= 1;
			stack[sp - 1] = stack[sp - 1] * stack[sp];
		case op::DIV =>
			sp -= 1;
			stack[sp - 1] = stack[sp - 1] / stack[sp];
		case op::MOD =>
			sp -= 1;
			stack[sp - 1] = stack[sp - 1] % stack[sp];
		case op::LT =>
			sp -= 1;
			stack[sp - 1] = if (stack[sp - 1] < stack[sp]) 1 else 0;
		case op::EQ =>
			sp -= 1;
			stack[sp - 1] = if (stack[sp - 1] == stack[sp]) 1 else 0;
		case op::JMP =>
			pc = in.arg: size;
		case op::JZ =>
			sp -= 1;
			if (stack[sp] == 0) pc = in.arg: size;
		case op::ALOAD =>
			stack[sp - 1] = mem[stack[sp - 1]];
		case op::ASTORE =>
			sp -= 1;
			const at = stack[sp];
			sp -= 1;
			mem[at] = stack[sp];
		};
	};
};

export fn run() f64 = {
	let mem: []i64 = alloc([0...], VM_MEM)!;
	defer free(mem);
	return execute(code, mem): f64;
};
