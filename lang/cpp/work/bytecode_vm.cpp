// bytecode_vm: a stack-machine interpreter running a program that sieves the
// primes below 30000, sums them, then counts the Collatz steps of every
// number below 1000. an instruction is an enum class opcode and its operand,
// dispatched with a switch, and the sieve's memory is a std::vector

#include "work.hpp"

#include <array>
#include <cstdint>
#include <utility>
#include <vector>

namespace work::bytecode_vm {

namespace {

constexpr std::size_t VM_MEM = 30000;
constexpr std::int64_t VM_COLLATZ = 1000;
constexpr std::size_t VM_STACK = 64;
constexpr std::size_t VM_LOCALS = 8;

enum class Op : std::uint8_t { Halt, Push, Load, Store, Add, Sub, Mul, Div, Mod, Lt, Eq, Jmp, Jz, Aload, Astore };

struct Insn {
    Op op;
    std::int64_t arg;
};

class Program {
  public:
    std::size_t emit(Op op, std::int64_t arg = 0) {
        code.push_back(Insn{op, arg});
        return code.size() - 1;
    }
    std::size_t here() const { return code.size(); }
    // point a jump at the next instruction emitted
    void patch(std::size_t at) { code[at].arg = static_cast<std::int64_t>(code.size()); }

    std::vector<Insn> code;
};

std::vector<Insn> program;

std::int64_t execute(const std::vector<Insn> &code, std::vector<std::int64_t> &mem) {
    std::array<std::int64_t, VM_STACK> stack;
    std::array<std::int64_t, VM_LOCALS> locals{};
    std::size_t sp = 0;
    std::size_t pc = 0;
    for (;;) {
        const Insn &in = code[pc++];
        switch (in.op) {
        case Op::Halt: return stack[sp - 1];
        case Op::Push: stack[sp++] = in.arg; break;
        case Op::Load: stack[sp++] = locals[in.arg]; break;
        case Op::Store: locals[in.arg] = stack[--sp]; break;
        case Op::Add:
            sp--;
            stack[sp - 1] = stack[sp - 1] + stack[sp];
            break;
        case Op::Sub:
            sp--;
            stack[sp - 1] = stack[sp - 1] - stack[sp];
            break;
        case Op::Mul:
            sp--;
            stack[sp - 1] = stack[sp - 1] * stack[sp];
            break;
        case Op::Div:
            sp--;
            stack[sp - 1] = stack[sp - 1] / stack[sp];
            break;
        case Op::Mod:
            sp--;
            stack[sp - 1] = stack[sp - 1] % stack[sp];
            break;
        case Op::Lt:
            sp--;
            stack[sp - 1] = stack[sp - 1] < stack[sp];
            break;
        case Op::Eq:
            sp--;
            stack[sp - 1] = stack[sp - 1] == stack[sp];
            break;
        case Op::Jmp: pc = static_cast<std::size_t>(in.arg); break;
        case Op::Jz:
            if (stack[--sp] == 0) pc = static_cast<std::size_t>(in.arg);
            break;
        case Op::Aload: stack[sp - 1] = mem[stack[sp - 1]]; break;
        case Op::Astore: {
            std::int64_t at = stack[--sp];
            mem[at] = stack[--sp];
            break;
        }
        }
    }
}

} // namespace

// locals: 0 i, 1 j, 2 sum, 3 x, 4 steps, 5 k
void init() {
    Program p;
    p.emit(Op::Push, 2);
    p.emit(Op::Store, 0);
    std::int64_t loop_i = p.here();
    p.emit(Op::Load, 0);
    p.emit(Op::Push, VM_MEM);
    p.emit(Op::Lt);
    std::size_t to_sieved = p.emit(Op::Jz);
    p.emit(Op::Load, 0);
    p.emit(Op::Aload);
    std::size_t to_prime = p.emit(Op::Jz);
    std::size_t to_next_i = p.emit(Op::Jmp);
    p.patch(to_prime);
    p.emit(Op::Load, 2);
    p.emit(Op::Load, 0);
    p.emit(Op::Add);
    p.emit(Op::Store, 2);
    p.emit(Op::Load, 0);
    p.emit(Op::Load, 0);
    p.emit(Op::Mul);
    p.emit(Op::Store, 1);
    std::int64_t loop_j = p.here();
    p.emit(Op::Load, 1);
    p.emit(Op::Push, VM_MEM);
    p.emit(Op::Lt);
    std::size_t to_next_i2 = p.emit(Op::Jz);
    p.emit(Op::Push, 1);
    p.emit(Op::Load, 1);
    p.emit(Op::Astore);
    p.emit(Op::Load, 1);
    p.emit(Op::Load, 0);
    p.emit(Op::Add);
    p.emit(Op::Store, 1);
    p.emit(Op::Jmp, loop_j);
    p.patch(to_next_i);
    p.patch(to_next_i2);
    p.emit(Op::Load, 0);
    p.emit(Op::Push, 1);
    p.emit(Op::Add);
    p.emit(Op::Store, 0);
    p.emit(Op::Jmp, loop_i);
    p.patch(to_sieved);
    p.emit(Op::Push, 1);
    p.emit(Op::Store, 5);
    std::int64_t loop_k = p.here();
    p.emit(Op::Load, 5);
    p.emit(Op::Push, VM_COLLATZ);
    p.emit(Op::Lt);
    std::size_t to_done = p.emit(Op::Jz);
    p.emit(Op::Load, 5);
    p.emit(Op::Store, 3);
    std::int64_t loop_x = p.here();
    p.emit(Op::Load, 3);
    p.emit(Op::Push, 1);
    p.emit(Op::Eq);
    std::size_t to_step = p.emit(Op::Jz);
    std::size_t to_next_k = p.emit(Op::Jmp);
    p.patch(to_step);
    p.emit(Op::Load, 4);
    p.emit(Op::Push, 1);
    p.emit(Op::Add);
    p.emit(Op::Store, 4);
    p.emit(Op::Load, 3);
    p.emit(Op::Push, 2);
    p.emit(Op::Mod);
    std::size_t to_even = p.emit(Op::Jz);
    p.emit(Op::Load, 3);
    p.emit(Op::Push, 3);
    p.emit(Op::Mul);
    p.emit(Op::Push, 1);
    p.emit(Op::Add);
    p.emit(Op::Store, 3);
    p.emit(Op::Jmp, loop_x);
    p.patch(to_even);
    p.emit(Op::Load, 3);
    p.emit(Op::Push, 2);
    p.emit(Op::Div);
    p.emit(Op::Store, 3);
    p.emit(Op::Jmp, loop_x);
    p.patch(to_next_k);
    p.emit(Op::Load, 5);
    p.emit(Op::Push, 1);
    p.emit(Op::Add);
    p.emit(Op::Store, 5);
    p.emit(Op::Jmp, loop_k);
    p.patch(to_done);
    p.emit(Op::Load, 2);
    p.emit(Op::Load, 4);
    p.emit(Op::Add);
    p.emit(Op::Halt);
    program = std::move(p.code);
}

double run() {
    std::vector<std::int64_t> mem(VM_MEM);
    return static_cast<double>(execute(program, mem));
}

} // namespace work::bytecode_vm
