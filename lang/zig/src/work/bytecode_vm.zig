//! bytecode_vm: a stack-machine interpreter running a program that sieves the
//! primes below 30000, sums them, then counts the Collatz steps of every number
//! below 1000. zig dispatches with a switch over an enum opcode

const std = @import("std");
const common = @import("common.zig");

const VM_MEM = 30000;
const VM_COLLATZ = 1000;
const VM_CODE = 128;
const VM_STACK = 64;
const VM_LOCALS = 8;

const Op = enum(u8) { halt, push, load, store, add, sub, mul, div, mod, lt, eq, jmp, jz, aload, astore };

const Insn = struct {
    op: Op,
    arg: i64,
};

var vm_code: [VM_CODE]Insn = undefined;
var vm_len: usize = 0;

fn emit(op: Op, arg: i64) usize {
    vm_code[vm_len] = .{ .op = op, .arg = arg };
    vm_len += 1;
    return vm_len - 1;
}

fn here() i64 {
    return @intCast(vm_len);
}

fn patch(at: usize) void {
    vm_code[at].arg = here();
}

// locals: 0 i, 1 j, 2 sum, 3 x, 4 steps, 5 k
pub fn init() void {
    vm_len = 0;
    _ = emit(.push, 2);
    _ = emit(.store, 0);
    const loop_i = here();
    _ = emit(.load, 0);
    _ = emit(.push, VM_MEM);
    _ = emit(.lt, 0);
    const to_sieved = emit(.jz, 0);
    _ = emit(.load, 0);
    _ = emit(.aload, 0);
    const to_prime = emit(.jz, 0);
    const to_next_i = emit(.jmp, 0);
    patch(to_prime);
    _ = emit(.load, 2);
    _ = emit(.load, 0);
    _ = emit(.add, 0);
    _ = emit(.store, 2);
    _ = emit(.load, 0);
    _ = emit(.load, 0);
    _ = emit(.mul, 0);
    _ = emit(.store, 1);
    const loop_j = here();
    _ = emit(.load, 1);
    _ = emit(.push, VM_MEM);
    _ = emit(.lt, 0);
    const to_next_i2 = emit(.jz, 0);
    _ = emit(.push, 1);
    _ = emit(.load, 1);
    _ = emit(.astore, 0);
    _ = emit(.load, 1);
    _ = emit(.load, 0);
    _ = emit(.add, 0);
    _ = emit(.store, 1);
    _ = emit(.jmp, loop_j);
    patch(to_next_i);
    patch(to_next_i2);
    _ = emit(.load, 0);
    _ = emit(.push, 1);
    _ = emit(.add, 0);
    _ = emit(.store, 0);
    _ = emit(.jmp, loop_i);
    patch(to_sieved);
    _ = emit(.push, 1);
    _ = emit(.store, 5);
    const loop_k = here();
    _ = emit(.load, 5);
    _ = emit(.push, VM_COLLATZ);
    _ = emit(.lt, 0);
    const to_done = emit(.jz, 0);
    _ = emit(.load, 5);
    _ = emit(.store, 3);
    const loop_x = here();
    _ = emit(.load, 3);
    _ = emit(.push, 1);
    _ = emit(.eq, 0);
    const to_step = emit(.jz, 0);
    const to_next_k = emit(.jmp, 0);
    patch(to_step);
    _ = emit(.load, 4);
    _ = emit(.push, 1);
    _ = emit(.add, 0);
    _ = emit(.store, 4);
    _ = emit(.load, 3);
    _ = emit(.push, 2);
    _ = emit(.mod, 0);
    const to_even = emit(.jz, 0);
    _ = emit(.load, 3);
    _ = emit(.push, 3);
    _ = emit(.mul, 0);
    _ = emit(.push, 1);
    _ = emit(.add, 0);
    _ = emit(.store, 3);
    _ = emit(.jmp, loop_x);
    patch(to_even);
    _ = emit(.load, 3);
    _ = emit(.push, 2);
    _ = emit(.div, 0);
    _ = emit(.store, 3);
    _ = emit(.jmp, loop_x);
    patch(to_next_k);
    _ = emit(.load, 5);
    _ = emit(.push, 1);
    _ = emit(.add, 0);
    _ = emit(.store, 5);
    _ = emit(.jmp, loop_k);
    patch(to_done);
    _ = emit(.load, 2);
    _ = emit(.load, 4);
    _ = emit(.add, 0);
    _ = emit(.halt, 0);
}

fn exec(code: []const Insn, mem: []i64) i64 {
    var stack: [VM_STACK]i64 = undefined;
    var locals: [VM_LOCALS]i64 = @splat(0);
    var sp: usize = 0;
    var pc: usize = 0;
    while (true) {
        const in = code[pc];
        pc += 1;
        switch (in.op) {
            .halt => return stack[sp - 1],
            .push => {
                stack[sp] = in.arg;
                sp += 1;
            },
            .load => {
                stack[sp] = locals[@intCast(in.arg)];
                sp += 1;
            },
            .store => {
                sp -= 1;
                locals[@intCast(in.arg)] = stack[sp];
            },
            .add => {
                sp -= 1;
                stack[sp - 1] = stack[sp - 1] + stack[sp];
            },
            .sub => {
                sp -= 1;
                stack[sp - 1] = stack[sp - 1] - stack[sp];
            },
            .mul => {
                sp -= 1;
                stack[sp - 1] = stack[sp - 1] * stack[sp];
            },
            .div => {
                sp -= 1;
                stack[sp - 1] = @divTrunc(stack[sp - 1], stack[sp]);
            },
            .mod => {
                sp -= 1;
                stack[sp - 1] = @rem(stack[sp - 1], stack[sp]);
            },
            .lt => {
                sp -= 1;
                stack[sp - 1] = @intFromBool(stack[sp - 1] < stack[sp]);
            },
            .eq => {
                sp -= 1;
                stack[sp - 1] = @intFromBool(stack[sp - 1] == stack[sp]);
            },
            .jmp => pc = @intCast(in.arg),
            .jz => {
                sp -= 1;
                if (stack[sp] == 0) pc = @intCast(in.arg);
            },
            .aload => stack[sp - 1] = mem[@intCast(stack[sp - 1])],
            .astore => {
                sp -= 1;
                const at: usize = @intCast(stack[sp]);
                sp -= 1;
                mem[at] = stack[sp];
            },
        }
    }
}

pub fn run() f64 {
    const mem = common.gpa.alloc(i64, VM_MEM) catch return -1.0;
    defer common.gpa.free(mem);
    @memset(mem, 0);
    return @floatFromInt(exec(vm_code[0..vm_len], mem));
}
