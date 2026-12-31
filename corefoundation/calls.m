// SPDX-License-Identifier: Apache-2.0
// The way between a call and memory, in the instructions of each processor. types.h has the memory: struct call.
#include "types.h"

// Another object may take the message as it came: this gives the function to go on to, with the registers changed,
// or nothing after the message was answered and its result is in the registers.
CF_PRIVATE __attribute__((used)) void (*_CFForward(struct call *call, bool to_memory))(void);

#if defined(__x86_64__)

__attribute__((naked)) void _CFCall(struct call *call, void (*function)(void)) {
    __asm__(".cfi_def_cfa_offset 16\n"
            "pushq %rbp\n"
            ".cfi_offset %rbp, -16\n"
            "movq %rsp, %rbp\n"
            ".cfi_def_cfa_register %rbp\n"
            "pushq %rbx\n"
            "pushq %r12\n"
            ".cfi_offset %rbx, -24\n"
            ".cfi_offset %r12, -32\n"
            "movq %rdi, %rbx\n"
            "movq %rsi, %r12\n"
            // What goes on the stack, a word at a time.
            "movq 208(%rbx), %rcx\n"
            "subq %rcx, %rsp\n"
            "movq 200(%rbx), %rsi\n"
            "movq %rsp, %rdi\n"
            "shrq $3, %rcx\n"
            "rep movsq\n"
            "movaps 64(%rbx), %xmm0\n"
            "movaps 80(%rbx), %xmm1\n"
            "movaps 96(%rbx), %xmm2\n"
            "movaps 112(%rbx), %xmm3\n"
            "movaps 128(%rbx), %xmm4\n"
            "movaps 144(%rbx), %xmm5\n"
            "movaps 160(%rbx), %xmm6\n"
            "movaps 176(%rbx), %xmm7\n"
            "movq (%rbx), %rdi\n"
            "movq 8(%rbx), %rsi\n"
            "movq 16(%rbx), %rdx\n"
            "movq 24(%rbx), %rcx\n"
            "movq 32(%rbx), %r8\n"
            "movq 40(%rbx), %r9\n"
            "movq 192(%rbx), %rax\n"
            "callq *%r12\n"
            "movq %rax, (%rbx)\n"
            "movq %rdx, 8(%rbx)\n"
            "movaps %xmm0, 64(%rbx)\n"
            "movaps %xmm1, 80(%rbx)\n"
            "cmpq $1, 216(%rbx)\n"
            "jb 1f\n"
            "fstpt 224(%rbx)\n"
            "je 1f\n"
            "fstpt 240(%rbx)\n"
            "1: leaq -16(%rbp), %rsp\n"
            "popq %r12\n"
            "popq %rbx\n"
            "popq %rbp\n"
            "retq\n");
}

#define UNANSWERED(to_memory) \
    __asm__(".cfi_def_cfa_offset 16\n" \
            "pushq %rbp\n" \
            ".cfi_offset %rbp, -16\n" \
            "movq %rsp, %rbp\n" \
            ".cfi_def_cfa_register %rbp\n" \
            "subq $256, %rsp\n" \
            "movq %rdi, (%rsp)\n" \
            "movq %rsi, 8(%rsp)\n" \
            "movq %rdx, 16(%rsp)\n" \
            "movq %rcx, 24(%rsp)\n" \
            "movq %r8, 32(%rsp)\n" \
            "movq %r9, 40(%rsp)\n" \
            "movaps %xmm0, 64(%rsp)\n" \
            "movaps %xmm1, 80(%rsp)\n" \
            "movaps %xmm2, 96(%rsp)\n" \
            "movaps %xmm3, 112(%rsp)\n" \
            "movaps %xmm4, 128(%rsp)\n" \
            "movaps %xmm5, 144(%rsp)\n" \
            "movaps %xmm6, 160(%rsp)\n" \
            "movaps %xmm7, 176(%rsp)\n" \
            "movq %rax, 192(%rsp)\n" \
            "leaq 16(%rbp), %rax\n" \
            "movq %rax, 200(%rsp)\n" \
            "movq $0, 216(%rsp)\n" \
            "movq %rsp, %rdi\n" \
            "movl $" #to_memory ", %esi\n" \
            "callq __CFForward\n" \
            "testq %rax, %rax\n" \
            "je 1f\n" \
            "movq %rax, %r11\n" \
            "movq (%rsp), %rdi\n" \
            "movq 8(%rsp), %rsi\n" \
            "movq 16(%rsp), %rdx\n" \
            "movq 24(%rsp), %rcx\n" \
            "movq 32(%rsp), %r8\n" \
            "movq 40(%rsp), %r9\n" \
            "movaps 64(%rsp), %xmm0\n" \
            "movaps 80(%rsp), %xmm1\n" \
            "movaps 96(%rsp), %xmm2\n" \
            "movaps 112(%rsp), %xmm3\n" \
            "movaps 128(%rsp), %xmm4\n" \
            "movaps 144(%rsp), %xmm5\n" \
            "movaps 160(%rsp), %xmm6\n" \
            "movaps 176(%rsp), %xmm7\n" \
            "movq 192(%rsp), %rax\n" \
            "leave\n" \
            "jmpq *%r11\n" \
            "1: cmpq $1, 216(%rsp)\n" \
            "jb 2f\n" \
            "je 3f\n" \
            "fldt 240(%rsp)\n" \
            "3: fldt 224(%rsp)\n" \
            "2: movq (%rsp), %rax\n" \
            "movq 8(%rsp), %rdx\n" \
            "movaps 64(%rsp), %xmm0\n" \
            "movaps 80(%rsp), %xmm1\n" \
            "leave\n" \
            "retq\n")
__attribute__((naked)) void _CFUnanswered(void) { UNANSWERED(0); }
__attribute__((naked)) void _CFUnansweredToMemory(void) { UNANSWERED(1); }

#else

__attribute__((naked)) void _CFCall(struct call *call, void (*function)(void)) {
    __asm__("stp x29, x30, [sp, #-32]!\n"
            "stp x19, x20, [sp, #16]\n"
            "mov x29, sp\n"
            ".cfi_def_cfa x29, 32\n"
            ".cfi_offset x30, -24\n"
            ".cfi_offset x29, -32\n"
            ".cfi_offset x19, -16\n"
            ".cfi_offset x20, -8\n"
            "mov x19, x0\n"
            "mov x20, x1\n"
            "ldp x10, x11, [x19, #200]\n"
            "sub sp, sp, x11\n"
            "mov x12, sp\n"
            "1: cbz x11, 2f\n"
            "ldp x13, x14, [x10], #16\n"
            "stp x13, x14, [x12], #16\n"
            "sub x11, x11, #16\n"
            "b 1b\n"
            "2: ldp q0, q1, [x19, #64]\n"
            "ldp q2, q3, [x19, #96]\n"
            "ldp q4, q5, [x19, #128]\n"
            "ldp q6, q7, [x19, #160]\n"
            "ldp x0, x1, [x19]\n"
            "ldp x2, x3, [x19, #16]\n"
            "ldp x4, x5, [x19, #32]\n"
            "ldp x6, x7, [x19, #48]\n"
            "ldr x8, [x19, #192]\n"
            "blr x20\n"
            "stp x0, x1, [x19]\n"
            "stp q0, q1, [x19, #64]\n"
            "stp q2, q3, [x19, #96]\n"
            "mov sp, x29\n"
            "ldp x19, x20, [sp, #16]\n"
            "ldp x29, x30, [sp], #32\n"
            "ret\n");
}

__attribute__((naked)) void _CFUnanswered(void) {
    __asm__("stp x29, x30, [sp, #-16]!\n"
            "mov x29, sp\n"
            ".cfi_def_cfa x29, 16\n"
            ".cfi_offset x30, -8\n"
            ".cfi_offset x29, -16\n"
            "sub sp, sp, #256\n"
            "stp x0, x1, [sp]\n"
            "stp x2, x3, [sp, #16]\n"
            "stp x4, x5, [sp, #32]\n"
            "stp x6, x7, [sp, #48]\n"
            "stp q0, q1, [sp, #64]\n"
            "stp q2, q3, [sp, #96]\n"
            "stp q4, q5, [sp, #128]\n"
            "stp q6, q7, [sp, #160]\n"
            "add x9, x29, #16\n"
            "stp x8, x9, [sp, #192]\n"
            "mov x0, sp\n"
            "mov w1, #0\n"
            "bl __CFForward\n"
            "cbz x0, 1f\n"
            "mov x16, x0\n"
            "ldp x0, x1, [sp]\n"
            "ldp x2, x3, [sp, #16]\n"
            "ldp x4, x5, [sp, #32]\n"
            "ldp x6, x7, [sp, #48]\n"
            "ldp q0, q1, [sp, #64]\n"
            "ldp q2, q3, [sp, #96]\n"
            "ldp q4, q5, [sp, #128]\n"
            "ldp q6, q7, [sp, #160]\n"
            "ldr x8, [sp, #192]\n"
            "mov sp, x29\n"
            "ldp x29, x30, [sp], #16\n"
            "br x16\n"
            "1: ldp x0, x1, [sp]\n"
            "ldp q0, q1, [sp, #64]\n"
            "ldp q2, q3, [sp, #96]\n"
            "mov sp, x29\n"
            "ldp x29, x30, [sp], #16\n"
            "ret\n");
}
void _CFUnansweredToMemory(void) { __builtin_trap(); }
#endif
