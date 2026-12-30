// SPDX-License-Identifier: Apache-2.0
#import "common.h"

id *_NSGather(id first, va_list rest, NSUInteger *count) {
    NSUInteger room = 16, used = 0;
    id *objects = _NSRoom(room);
    for (id object = first; object; object = va_arg(rest, id)) {
        if (used == room) objects = realloc(objects, (room *= 2) * sizeof(id));
        objects[used++] = object;
    }
    *count = used;
    return objects;
}

static void merge(id *objects, id *room, NSUInteger count, NSComparator comparator) {
    if (count <= 8) {
        for (NSUInteger next = 1; next < count; next++) {
            id object = objects[next];
            NSUInteger place = next;
            for (; place && comparator(objects[place - 1], object) == NSOrderedDescending; place--)
                objects[place] = objects[place - 1];
            objects[place] = object;
        }
        return;
    }
    NSUInteger half = count / 2;
    merge(objects, room, half, comparator);
    merge(objects + half, room, count - half, comparator);
    if (comparator(objects[half - 1], objects[half]) != NSOrderedDescending) return;
    memcpy(room, objects, half * sizeof(id));
    for (NSUInteger one = 0, other = half, place = 0; one < half; place++) {
        BOOL later = other < count && comparator(room[one], objects[other]) == NSOrderedDescending;
        objects[place] = later ? objects[other++] : room[one++];
    }
}

void _NSSort(id *objects, NSUInteger count, NSComparator comparator) {
    // A comparison may throw, and the objects have to be all there then: a copy is what gets sorted.
    NSMutableData *room = [[NSMutableData alloc] initWithLength:(count + count / 2 + 1) * sizeof(id)];
    [room autorelease];
    id *copy = [room mutableBytes];
    memcpy(copy, objects, count * sizeof(id));
    merge(copy, copy + count, count, comparator);
    memcpy(objects, copy, count * sizeof(id));
}

void _NSIndent(NSMutableString *text, NSUInteger level) {
    while (level--) [text appendString:@"    "];
}

static void quote(NSMutableString *text, NSString *string) {
    NSUInteger length = [string length];
    BOOL plain = length != 0;
    for (NSUInteger index = 0; plain && index < length; index++) {
        unichar one = [string characterAtIndex:index];
        plain = one < 128 && isalnum(one);
    }
    if (plain) {
        [text appendString:string];
        return;
    }
    [text appendString:@"\""];
    for (NSUInteger index = 0; index < length; index++) {
        unichar one = [string characterAtIndex:index];
        switch (one) {
        case '"': [text appendString:@"\\\""]; break;
        case '\\': [text appendString:@"\\\\"]; break;
        case '\n': [text appendString:@"\\n"]; break;
        case '\r': [text appendString:@"\\r"]; break;
        case '\t': [text appendString:@"\\t"]; break;
        default:
            if (one >= ' ' && one < 127)
                [text appendFormat:@"%c", one];
            else if (one < 128)
                [text appendFormat:@"\\%03o", one];
            else
                [text appendFormat:@"\\U%04x", one];
        }
    }
    [text appendString:@"\""];
}

void _NSWrite(NSMutableString *text, id object, id locale, NSUInteger level) {
    if ([object respondsToSelector:@selector(descriptionWithLocale:indent:)]) {
        [text appendString:[object descriptionWithLocale:locale indent:level]];
    } else if (![object isKindOfClass:[NSString class]] &&
               [object respondsToSelector:@selector(descriptionWithLocale:)]) {
        quote(text, [object descriptionWithLocale:locale]);
    } else {
        quote(text, [object description]);
    }
}
