// SPDX-License-Identifier: Apache-2.0
// Reads the types that `@encode` writes, and says where x86_64 and arm64 put values of them in a call.
#include "types.h"

#pragma mark Types

static const char *skipped(const char *type) {
    while (*type && strchr("rnNoORVA", *type)) type++;
    return type;
}
static size_t rounded(size_t size, size_t to) { return (size + to - 1) / to * to; }

static const char *measured(const char *type, size_t *size, size_t *alignment, size_t at, Leaf leaf);

// The fields of a structure or union, after its bracket.
static const char *fields(const char *type, char end, size_t *size, size_t *alignment, size_t at, Leaf leaf) {
    *size = 0;
    *alignment = 1;
    // Its name, and a `=` where the fields are said.
    while (*type && *type != '=' && *type != end) type++;
    if (*type == '=') type++;
    size_t bits = 0;
    while (*type && *type != end) {
        if (*type == '"') type = strchr(type + 1, '"') + 1;
        if (*type == 'b') {
            size_t count = strtoul(type + 1, (char **)&type, 10), first = *size * 8 + (end == ')' ? 0 : bits);
            if (leaf && count) leaf('b', at + first / 8, (first + count - 1) / 8 - first / 8 + 1);
            if (end == ')')
                *size = MAX(*size, (count + 7) / 8);
            else
                bits += count;
            // The fields around them say the rest of how it lies in memory.
            if (*alignment < 4) *alignment = 4;
            continue;
        }
        *size += (bits + 7) / 8;
        bits = 0;
        size_t one, its;
        measured(type, &one, &its, 0, NULL);
        size_t from = end == ')' ? 0 : rounded(*size, its);
        type = measured(type, &one, &its, at + from, leaf);
        *alignment = MAX(*alignment, its);
        *size = end == ')' ? MAX(*size, one) : from + one;
    }
    *size = rounded(*size + (bits + 7) / 8, *alignment);
    return *type ? type + 1 : type;
}

static const char *measured(const char *type, size_t *size, size_t *alignment, size_t at, Leaf leaf) {
    type = skipped(type);
    char letter = *type;
    switch (letter) {
#define KIND(letter, kind) \
    case letter: \
        *size = sizeof(kind); \
        *alignment = _Alignof(kind); \
        type++; \
        break;
        // clang-format off
    KIND('c', char) KIND('C', char) KIND('B', bool) KIND('s', short) KIND('S', short) KIND('i', int) KIND('I', int)
    KIND('l', int) KIND('L', int) KIND('q', long long) KIND('Q', long long) KIND('t', __int128) KIND('T', __int128)
    KIND('f', float) KIND('d', double) KIND('D', long double) KIND('#', Class) KIND(':', SEL) KIND('*', char *)
        // clang-format on
        case 'j': {
        // A complex number is two of its kind.
        size_t one;
        measured(type + 1, &one, alignment, at, leaf);
        type = measured(type + 1, &one, alignment, at + one, leaf);
        *size = 2 * one;
        return type;
    }
    case '@':
        *size = *alignment = sizeof(id);
        if (type[1] == '?') {
            type += 2;
            // The types of a block, which have brackets inside them.
            if (*type == '<')
                for (int depth = 0; *type; type++) {
                    if (*type == '<') depth++;
                    if (*type == '>' && --depth == 0) {
                        type++;
                        break;
                    }
                }
        }
        else { type = type[1] == '"' ? strchr(type + 2, '"') + 1 : type + 1; }
        break;
    case '^': {
        size_t ignored, too;
        type = type[1] == '?' ? type + 2 : measured(type + 1, &ignored, &too, 0, NULL);
        *size = *alignment = sizeof(void *);
        break;
    }
    case '[': {
        size_t count = strtoul(type + 1, (char **)&type, 10), one;
        const char *end = measured(type, &one, alignment, 0, NULL);
        for (size_t index = 0; leaf && index < count; index++) measured(type, &one, alignment, at + index * one, leaf);
        *size = one * count;
        return *end ? end + 1 : end;
    }
    case '{': return fields(type + 1, '}', size, alignment, at, leaf);
    case '(': return fields(type + 1, ')', size, alignment, at, leaf);
    default:
        // Nothing, or a type that has no letter.
        *size = 0;
        *alignment = 1;
        return *type ? type + 1 : type;
    }
    if (leaf) leaf(letter, at, *size);
    return type;
}
const char *_CFTypeMeasure(const char *type, size_t *size, size_t *alignment, Leaf leaf) {
    return measured(type, size, alignment, 0, leaf);
}

#pragma mark Places

// What was given out so far.
struct used {
    int words, vectors;
    size_t stack;
};

static void part(struct place *place, int kind, size_t index, size_t from, size_t size) {
    place->parts[place->count++] =
        (struct part){kind, (unsigned short)index, (unsigned short)from, (unsigned short)size};
}
static void on_stack(struct place *place, struct used *used, size_t size, size_t alignment) {
    used->stack = rounded(used->stack, alignment);
    place->count = 0;
    part(place, STACK, used->stack, 0, size);
    used->stack += size;
}

#if defined(__x86_64__)
// Each eight bytes go to a register of the one kind or the other. False for what goes to memory.
static bool placed(struct place *place, struct used *used, bool result) {
    __block struct { bool eight[2]; } whole = {{false, false}};
    __block bool top = false;
    __block int tops = 0;
    _CFTypeMeasure(place->type, &place->size, &place->alignment, ^(char letter, size_t offset, size_t size) {
        if (letter == 'D') {
            top = true;
            tops++;
            return;
        }
        for (size_t at = offset / 8; at <= (offset + size - 1) / 8 && at < 2; at++) {
            if (letter != 'f' && letter != 'd') whole.eight[at] = true;
        }
    });
    if (!place->size) return true;
    if (top) {
        // As a result alone, a long double or a complex of two has registers.
        const char *type = skipped(place->type);
        if (!result || place->size != 16 * (size_t)tops || (*type != 'D' && *type != 'j' && tops > 1)) return false;
        for (int one = 0; one < tops; one++) part(place, TOP, (size_t)one, 16 * (size_t)one, 16);
        return true;
    }
    if (place->size > 16) return false;
    int words = 0, vectors = 0, count = place->size > 8 ? 2 : 1;
    for (int one = 0; one < count; one++) whole.eight[one] ? words++ : vectors++;
    if (used->words + words > WORDS || used->vectors + vectors > VECTORS) return false;
    for (int one = 0; one < count; one++) {
        size_t from = 8 * (size_t)one, size = MIN(place->size - from, 8);
        size_t at = (size_t)(whole.eight[one] ? used->words++ : used->vectors++);
        part(place, whole.eight[one] ? WORD : VECTOR, at, from, size);
    }
    return true;
}
static void argument(struct place *place, struct used *used) {
    if (!placed(place, used, false)) on_stack(place, used, rounded(place->size, 8), MAX(place->alignment, 8));
}
static bool to_memory(struct place *result) {
    struct used used = {0};
    return !placed(result, &used, true);
}
#else
// Up to four numbers of the same kind, and nothing else, go to that many vector registers.
static size_t alike(struct place *place) {
    __block char kind = 0;
    __block size_t count = 0, one = 0;
    _CFTypeMeasure(place->type, &place->size, &place->alignment, ^(char letter, size_t offset, size_t size) {
        if (letter == 'D') letter = 'd';
        if ((letter != 'f' && letter != 'd') || (kind && kind != letter)) letter = 1;
        kind = kind == 1 ? 1 : letter;
        count = MAX(count, offset / size + 1);
        one = size;
    });
    return kind > 1 && count <= 4 && count * one == place->size ? count : 0;
}
static void argument(struct place *place, struct used *used) {
    size_t count = alike(place);
    if (count) {
        if (used->vectors + (int)count <= VECTORS) {
            size_t size = place->size / count;
            for (size_t one = 0; one < count; one++) part(place, VECTOR, (size_t)used->vectors++, one * size, size);
            return;
        }
        used->vectors = VECTORS;
        return on_stack(place, used, place->size, place->alignment);
    }
    size_t size = place->size, alignment = place->alignment;
    if (size > 16) {
        place->copied = true;
        size = alignment = 8;
    }
    if (!size) return;
    size_t words = (size + 7) / 8;
    if (used->words + (int)words <= WORDS) {
        for (size_t one = 0; one < words; one++)
            part(place, WORD, (size_t)used->words++, 8 * one, MIN(size - 8 * one, 8));
        return;
    }
    used->words = WORDS;
    // A number takes as much of the stack as it has bytes, and a structure whole words.
    bool structure = strchr("{([", *skipped(place->type)) != NULL && !place->copied;
    on_stack(place, used, size, structure ? MAX(alignment, 8) : alignment);
    if (structure) used->stack = rounded(used->stack, 8);
}
static bool to_memory(struct place *result) {
    struct used used = {0};
    if (!alike(result) && result->size > 16) return true;
    argument(result, &used);
    return false;
}
#endif

struct signature *_CFSignatureMake(const char *types) {
    if (!types || !*types) return NULL;
    int count = -1;
    size_t size, alignment;
    // After each type there may be a number that says where it was on the stack of older processors.
#define NUMBER(type) \
    while (*type && strchr("+-0123456789", *type)) type++
    for (const char *type = types; *type; count++) {
        type = _CFTypeMeasure(type, &size, &alignment, NULL);
        NUMBER(type);
    }
    struct signature *made = calloc(1, sizeof(*made) + (size_t)count * sizeof(struct place));
    made->count = count;
    for (const char *type = types; *type && strchr("rnNoORVA", *type); type++) made->oneway |= *type == 'V';
    // The types are kept one after another, each with an end of its own.
    char *copies = malloc(strlen(types) + (size_t)count + 2);
    struct used used = {0};
    for (int one = -1; one < count; one++) {
        struct place *place = one < 0 ? &made->result : &made->arguments[one];
        const char *end = _CFTypeMeasure(types, &size, &alignment, NULL);
        place->type = memcpy(copies, types, (size_t)(end - types));
        copies[end - types] = 0;
        copies += end - types + 1;
        types = end;
        NUMBER(types);
        if (one < 0) {
            made->to_memory = to_memory(place);
#if defined(__x86_64__)
            if (made->to_memory) used.words++;
#endif
        } else {
            argument(place, &used);
        }
        made->values = rounded(made->values, MAX(place->alignment, 8));
        place->offset = made->values;
        made->values += MAX(place->size, 8);
    }
    made->stack = rounded(used.stack, 16);
    return made;
}

#pragma mark Between values and registers

// A number that is shorter than its register fills it.
static unsigned long widened(const char *type, const void *value, size_t size) {
    unsigned long word = 0;
    switch (*skipped(type)) {
    case 'c': return (unsigned long)(long)*(const signed char *)value;
    case 's': return (unsigned long)(long)*(const short *)value;
    case 'i':
    case 'l': return (unsigned long)(long)*(const int *)value;
    }
    memcpy(&word, value, size);
    return word;
}
void _CFPlacePut(const struct place *place, const void *value, struct call *call, unsigned char *copies) {
    unsigned char *copy = copies;
    if (place->copied) {
        memcpy(copies, value, place->size);
        value = &copy;
    }
    for (const struct part *part = place->parts; part < place->parts + place->count; part++) {
        const unsigned char *from = (const unsigned char *)value + part->from;
        switch (part->kind) {
        case WORD:
            call->words[part->index] = place->copied ? (unsigned long)copy : widened(place->type, from, part->size);
            break;
        case VECTOR:
            memset(&call->vectors[part->index], 0, 16);
            memcpy(&call->vectors[part->index], from, part->size);
            break;
        case STACK: {
            size_t size = place->copied ? 8 : MIN(part->size, place->size);
            memcpy(call->stack + part->index, from, size);
            // On x86_64 a number takes a whole word there.
            if (part->size == 8 && size < 8 && !strchr("{([", *skipped(place->type)))
                *(unsigned long *)(void *)(call->stack + part->index) = widened(place->type, from, size);
            break;
        }
        case TOP: memcpy(&call->top[part->index], from, 16); break;
        }
    }
}
void _CFPlaceGet(const struct place *place, void *value, const struct call *call) {
    unsigned char *copy = NULL, *to = place->copied ? (unsigned char *)&copy : value;
    for (const struct part *part = place->parts; part < place->parts + place->count; part++) {
        const void *from = part->kind == WORD     ? (const void *)&call->words[part->index]
                           : part->kind == VECTOR ? (const void *)&call->vectors[part->index]
                           : part->kind == TOP    ? (const void *)&call->top[part->index]
                                                  : (const void *)(call->stack + part->index);
        memcpy(to + part->from, from, place->copied ? 8 : MIN(part->size, place->size));
    }
    if (place->copied) memcpy(value, copy, place->size);
}
