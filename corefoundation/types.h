// SPDX-License-Identifier: Apache-2.0
// What the letters of `@encode` say of a type, and where a processor puts the values of a call.
#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>

// The letter of a value in a type and where it is in it. Bits have the letter `b`, and the bytes they touch.
typedef void (^Leaf)(char letter, size_t offset, size_t size);

// The end of the type, its size and its alignment. The block gets each value that the type is made of, unless
// there is none.
CF_EXPORT const char *_CFTypeMeasure(const char *type, size_t *size, size_t *alignment, Leaf leaf);

#if defined(__x86_64__)
enum { WORDS = 6, VECTORS = 8 };
#else
enum { WORDS = 8, VECTORS = 8 };
#endif

// The registers of a call on its way in or out. calls.m has the places of these in assembler too.
struct call {
    // Those for whole numbers and addresses, and those for others. A result comes in the first of each.
    unsigned long words[8];
    struct {
        unsigned long half[2];
    } vectors[8];
    // x86_64: how many vector registers have something. arm64: where a big result goes.
    unsigned long extra;
    // The arguments that found no register.
    unsigned char *stack;
    unsigned long length;
    // x86_64 gives a long double in registers of its own: how many, and what was in them.
    unsigned long tops;
    struct {
        unsigned long half[2];
    } top[2];
};
_Static_assert(sizeof(struct call) == 256, "calls.m knows these places");

// Where a value goes: up to four parts, each in a register or on the stack.
struct place {
    const char *type;
    size_t size, alignment;
    // Where it is in the memory that keeps all the values of a call.
    size_t offset;
    // Only the address of a copy goes.
    bool copied;
    int count;
    struct part {
        enum { WORD, VECTOR, STACK, TOP } kind;
        unsigned short index;
        unsigned short from, size;
    } parts[4];
};

struct signature {
    int count;
    bool oneway;
    // The result, and then the arguments.
    size_t values, stack;
    // The result goes to memory whose address the caller gives.
    bool to_memory;
    struct place result, arguments[];
};
CF_PRIVATE struct signature *_CFSignatureMake(const char *types);
// Between memory for values and registers.
CF_PRIVATE void _CFPlacePut(const struct place *place, const void *value, struct call *call, unsigned char *copies);
CF_PRIVATE void _CFPlaceGet(const struct place *place, void *value, const struct call *call);
// Calls a function with the registers, and leaves the results in them.
CF_PRIVATE void _CFCall(struct call *call, void (*function)(void));
// What the runtime calls for a message without a method.
CF_PRIVATE void _CFUnanswered(void);
CF_PRIVATE void _CFUnansweredToMemory(void);
