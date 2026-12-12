//! bytecode_vm: a stack-machine interpreter running a program that sieves the
//! primes below 30000, sums them, then counts the Collatz steps of every
//! number below 1000. an instruction is an enum with its operand, dispatched
//! with match

use std::sync::OnceLock;

const VM_MEM: usize = 30000;
const VM_COLLATZ: i64 = 1000;
const VM_STACK: usize = 64;
const VM_LOCALS: usize = 8;

#[derive(Clone, Copy)]
enum Insn {
    Halt,
    Push(i64),
    Load(i64),
    Store(i64),
    Add,
    #[allow(dead_code)]
    Sub,
    Mul,
    Div,
    Mod,
    Lt,
    Eq,
    Jmp(i64),
    Jz(i64),
    Aload,
    Astore,
}

struct Program(Vec<Insn>);

impl Program {
    fn emit(&mut self, i: Insn) -> usize {
        self.0.push(i);
        self.0.len() - 1
    }

    fn len(&self) -> usize {
        self.0.len()
    }

    // point a forward jump at the next instruction
    fn patch(&mut self, at: usize) {
        let to = self.0.len() as i64;
        self.0[at] = match self.0[at] {
            Insn::Jz(_) => Insn::Jz(to),
            _ => Insn::Jmp(to),
        };
    }
}

static CODE: OnceLock<Vec<Insn>> = OnceLock::new();

// locals: 0 i, 1 j, 2 sum, 3 x, 4 steps, 5 k
pub fn init() {
    let mut p = Program(Vec::with_capacity(128));
    p.emit(Insn::Push(2));
    p.emit(Insn::Store(0));
    let loop_i = p.len() as i64;
    p.emit(Insn::Load(0));
    p.emit(Insn::Push(VM_MEM as i64));
    p.emit(Insn::Lt);
    let to_sieved = p.emit(Insn::Jz(0));
    p.emit(Insn::Load(0));
    p.emit(Insn::Aload);
    let to_prime = p.emit(Insn::Jz(0));
    let to_next_i = p.emit(Insn::Jmp(0));
    p.patch(to_prime);
    p.emit(Insn::Load(2));
    p.emit(Insn::Load(0));
    p.emit(Insn::Add);
    p.emit(Insn::Store(2));
    p.emit(Insn::Load(0));
    p.emit(Insn::Load(0));
    p.emit(Insn::Mul);
    p.emit(Insn::Store(1));
    let loop_j = p.len() as i64;
    p.emit(Insn::Load(1));
    p.emit(Insn::Push(VM_MEM as i64));
    p.emit(Insn::Lt);
    let to_next_i2 = p.emit(Insn::Jz(0));
    p.emit(Insn::Push(1));
    p.emit(Insn::Load(1));
    p.emit(Insn::Astore);
    p.emit(Insn::Load(1));
    p.emit(Insn::Load(0));
    p.emit(Insn::Add);
    p.emit(Insn::Store(1));
    p.emit(Insn::Jmp(loop_j));
    p.patch(to_next_i);
    p.patch(to_next_i2);
    p.emit(Insn::Load(0));
    p.emit(Insn::Push(1));
    p.emit(Insn::Add);
    p.emit(Insn::Store(0));
    p.emit(Insn::Jmp(loop_i));
    p.patch(to_sieved);
    p.emit(Insn::Push(1));
    p.emit(Insn::Store(5));
    let loop_k = p.len() as i64;
    p.emit(Insn::Load(5));
    p.emit(Insn::Push(VM_COLLATZ));
    p.emit(Insn::Lt);
    let to_done = p.emit(Insn::Jz(0));
    p.emit(Insn::Load(5));
    p.emit(Insn::Store(3));
    let loop_x = p.len() as i64;
    p.emit(Insn::Load(3));
    p.emit(Insn::Push(1));
    p.emit(Insn::Eq);
    let to_step = p.emit(Insn::Jz(0));
    let to_next_k = p.emit(Insn::Jmp(0));
    p.patch(to_step);
    p.emit(Insn::Load(4));
    p.emit(Insn::Push(1));
    p.emit(Insn::Add);
    p.emit(Insn::Store(4));
    p.emit(Insn::Load(3));
    p.emit(Insn::Push(2));
    p.emit(Insn::Mod);
    let to_even = p.emit(Insn::Jz(0));
    p.emit(Insn::Load(3));
    p.emit(Insn::Push(3));
    p.emit(Insn::Mul);
    p.emit(Insn::Push(1));
    p.emit(Insn::Add);
    p.emit(Insn::Store(3));
    p.emit(Insn::Jmp(loop_x));
    p.patch(to_even);
    p.emit(Insn::Load(3));
    p.emit(Insn::Push(2));
    p.emit(Insn::Div);
    p.emit(Insn::Store(3));
    p.emit(Insn::Jmp(loop_x));
    p.patch(to_next_k);
    p.emit(Insn::Load(5));
    p.emit(Insn::Push(1));
    p.emit(Insn::Add);
    p.emit(Insn::Store(5));
    p.emit(Insn::Jmp(loop_k));
    p.patch(to_done);
    p.emit(Insn::Load(2));
    p.emit(Insn::Load(4));
    p.emit(Insn::Add);
    p.emit(Insn::Halt);
    CODE.set(p.0).ok();
}

fn execute(code: &[Insn], mem: &mut [i64]) -> i64 {
    let mut stack = [0i64; VM_STACK];
    let mut locals = [0i64; VM_LOCALS];
    let mut sp = 0usize;
    let mut pc = 0usize;
    loop {
        let ins = code[pc];
        pc += 1;
        match ins {
            Insn::Halt => return stack[sp - 1],
            Insn::Push(v) => {
                stack[sp] = v;
                sp += 1;
            }
            Insn::Load(at) => {
                stack[sp] = locals[at as usize];
                sp += 1;
            }
            Insn::Store(at) => {
                sp -= 1;
                locals[at as usize] = stack[sp];
            }
            Insn::Add => {
                sp -= 1;
                stack[sp - 1] += stack[sp];
            }
            Insn::Sub => {
                sp -= 1;
                stack[sp - 1] -= stack[sp];
            }
            Insn::Mul => {
                sp -= 1;
                stack[sp - 1] *= stack[sp];
            }
            Insn::Div => {
                sp -= 1;
                stack[sp - 1] /= stack[sp];
            }
            Insn::Mod => {
                sp -= 1;
                stack[sp - 1] %= stack[sp];
            }
            Insn::Lt => {
                sp -= 1;
                stack[sp - 1] = (stack[sp - 1] < stack[sp]) as i64;
            }
            Insn::Eq => {
                sp -= 1;
                stack[sp - 1] = (stack[sp - 1] == stack[sp]) as i64;
            }
            Insn::Jmp(to) => pc = to as usize,
            Insn::Jz(to) => {
                sp -= 1;
                if stack[sp] == 0 {
                    pc = to as usize;
                }
            }
            Insn::Aload => stack[sp - 1] = mem[stack[sp - 1] as usize],
            Insn::Astore => {
                mem[stack[sp - 1] as usize] = stack[sp - 2];
                sp -= 2;
            }
        }
    }
}

pub fn run() -> f64 {
    let mut mem = vec![0i64; VM_MEM];
    execute(CODE.get().unwrap(), &mut mem) as f64
}
