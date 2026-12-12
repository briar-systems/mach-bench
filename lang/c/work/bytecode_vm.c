// bytecode_vm: a stack-machine interpreter running a program that sieves the
// primes below 30000, sums them, then counts the Collatz steps of every number
// below 1000. C dispatches with a switch over an opcode byte

#include "work.h"

#define VM_MEM 30000
#define VM_COLLATZ 1000
#define VM_CODE 128
#define VM_STACK 64
#define VM_LOCALS 8

enum {
    OP_HALT,
    OP_PUSH,
    OP_LOAD,
    OP_STORE,
    OP_ADD,
    OP_SUB,
    OP_MUL,
    OP_DIV,
    OP_MOD,
    OP_LT,
    OP_EQ,
    OP_JMP,
    OP_JZ,
    OP_ALOAD,
    OP_ASTORE,
};

typedef struct {
    uint8_t op;
    int64_t arg;
} insn;

static insn vm_code[VM_CODE];
static int vm_len;

static int emit(uint8_t op, int64_t arg) {
    vm_code[vm_len].op = op;
    vm_code[vm_len].arg = arg;
    return vm_len++;
}

static void patch(int at) { vm_code[at].arg = vm_len; }

// locals: 0 i, 1 j, 2 sum, 3 x, 4 steps, 5 k
void w_bytecode_vm_init(void) {
    vm_len = 0;
    emit(OP_PUSH, 2);
    emit(OP_STORE, 0);
    int loop_i = vm_len;
    emit(OP_LOAD, 0);
    emit(OP_PUSH, VM_MEM);
    emit(OP_LT, 0);
    int to_sieved = emit(OP_JZ, 0);
    emit(OP_LOAD, 0);
    emit(OP_ALOAD, 0);
    int to_prime = emit(OP_JZ, 0);
    int to_next_i = emit(OP_JMP, 0);
    patch(to_prime);
    emit(OP_LOAD, 2);
    emit(OP_LOAD, 0);
    emit(OP_ADD, 0);
    emit(OP_STORE, 2);
    emit(OP_LOAD, 0);
    emit(OP_LOAD, 0);
    emit(OP_MUL, 0);
    emit(OP_STORE, 1);
    int loop_j = vm_len;
    emit(OP_LOAD, 1);
    emit(OP_PUSH, VM_MEM);
    emit(OP_LT, 0);
    int to_next_i2 = emit(OP_JZ, 0);
    emit(OP_PUSH, 1);
    emit(OP_LOAD, 1);
    emit(OP_ASTORE, 0);
    emit(OP_LOAD, 1);
    emit(OP_LOAD, 0);
    emit(OP_ADD, 0);
    emit(OP_STORE, 1);
    emit(OP_JMP, loop_j);
    patch(to_next_i);
    patch(to_next_i2);
    emit(OP_LOAD, 0);
    emit(OP_PUSH, 1);
    emit(OP_ADD, 0);
    emit(OP_STORE, 0);
    emit(OP_JMP, loop_i);
    patch(to_sieved);
    emit(OP_PUSH, 1);
    emit(OP_STORE, 5);
    int loop_k = vm_len;
    emit(OP_LOAD, 5);
    emit(OP_PUSH, VM_COLLATZ);
    emit(OP_LT, 0);
    int to_done = emit(OP_JZ, 0);
    emit(OP_LOAD, 5);
    emit(OP_STORE, 3);
    int loop_x = vm_len;
    emit(OP_LOAD, 3);
    emit(OP_PUSH, 1);
    emit(OP_EQ, 0);
    int to_step = emit(OP_JZ, 0);
    int to_next_k = emit(OP_JMP, 0);
    patch(to_step);
    emit(OP_LOAD, 4);
    emit(OP_PUSH, 1);
    emit(OP_ADD, 0);
    emit(OP_STORE, 4);
    emit(OP_LOAD, 3);
    emit(OP_PUSH, 2);
    emit(OP_MOD, 0);
    int to_even = emit(OP_JZ, 0);
    emit(OP_LOAD, 3);
    emit(OP_PUSH, 3);
    emit(OP_MUL, 0);
    emit(OP_PUSH, 1);
    emit(OP_ADD, 0);
    emit(OP_STORE, 3);
    emit(OP_JMP, loop_x);
    patch(to_even);
    emit(OP_LOAD, 3);
    emit(OP_PUSH, 2);
    emit(OP_DIV, 0);
    emit(OP_STORE, 3);
    emit(OP_JMP, loop_x);
    patch(to_next_k);
    emit(OP_LOAD, 5);
    emit(OP_PUSH, 1);
    emit(OP_ADD, 0);
    emit(OP_STORE, 5);
    emit(OP_JMP, loop_k);
    patch(to_done);
    emit(OP_LOAD, 2);
    emit(OP_LOAD, 4);
    emit(OP_ADD, 0);
    emit(OP_HALT, 0);
}

static int64_t run(const insn *code, int64_t *mem) {
    int64_t stack[VM_STACK];
    int64_t locals[VM_LOCALS] = {0};
    int sp = 0;
    size_t pc = 0;
    for (;;) {
        const insn *in = &code[pc++];
        switch (in->op) {
        case OP_HALT:
            return stack[sp - 1];
        case OP_PUSH:
            stack[sp++] = in->arg;
            break;
        case OP_LOAD:
            stack[sp++] = locals[in->arg];
            break;
        case OP_STORE:
            locals[in->arg] = stack[--sp];
            break;
        case OP_ADD:
            sp--;
            stack[sp - 1] = stack[sp - 1] + stack[sp];
            break;
        case OP_SUB:
            sp--;
            stack[sp - 1] = stack[sp - 1] - stack[sp];
            break;
        case OP_MUL:
            sp--;
            stack[sp - 1] = stack[sp - 1] * stack[sp];
            break;
        case OP_DIV:
            sp--;
            stack[sp - 1] = stack[sp - 1] / stack[sp];
            break;
        case OP_MOD:
            sp--;
            stack[sp - 1] = stack[sp - 1] % stack[sp];
            break;
        case OP_LT:
            sp--;
            stack[sp - 1] = stack[sp - 1] < stack[sp];
            break;
        case OP_EQ:
            sp--;
            stack[sp - 1] = stack[sp - 1] == stack[sp];
            break;
        case OP_JMP:
            pc = (size_t)in->arg;
            break;
        case OP_JZ:
            if (stack[--sp] == 0) pc = (size_t)in->arg;
            break;
        case OP_ALOAD:
            stack[sp - 1] = mem[stack[sp - 1]];
            break;
        case OP_ASTORE: {
            int64_t at = stack[--sp];
            mem[at] = stack[--sp];
            break;
        }
        default:
            return -1;
        }
    }
}

double w_bytecode_vm(void) {
    int64_t *mem = calloc(VM_MEM, sizeof *mem);
    if (mem == NULL) return -1.0;
    int64_t result = run(vm_code, mem);
    free(mem);
    return (double)result;
}
