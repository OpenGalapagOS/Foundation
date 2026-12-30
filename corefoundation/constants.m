// SPDX-License-Identifier: Apache-2.0
// The numbers and collections that Apple's compiler writes into a program as they stand, where the program is for
// macOS 11 or later. How they are laid out is the compiler's: LLVM's branch at Apple has it.
#include "classes.h"

@interface NSConstantIntegerNumber : NSNumber {
  @public
    const char *type;
    long long value;
}
@end
@implementation NSConstantIntegerNumber
NOT_COUNTED
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
- (const char *)objCType {
    return type;
}
- (void)getValue:(void *)room {
    switch (*type) {
    case 'c':
    case 'C':
    case 'B': *(char *)room = (char)value; break;
    case 's':
    case 'S': *(short *)room = (short)value; break;
    case 'i':
    case 'I': *(int *)room = (int)value; break;
    default: *(long long *)room = value;
    }
}
@end

@interface NSConstantFloatNumber : NSNumber {
  @public
    float value;
}
@end
@implementation NSConstantFloatNumber
NOT_COUNTED
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
- (const char *)objCType {
    return @encode(float);
}
- (void)getValue:(void *)room {
    *(float *)room = value;
}
@end

@interface NSConstantDoubleNumber : NSNumber {
  @public
    double value;
}
@end
@implementation NSConstantDoubleNumber
NOT_COUNTED
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
- (const char *)objCType {
    return @encode(double);
}
- (void)getValue:(void *)room {
    *(double *)room = value;
}
@end

@interface NSConstantArray : NSArray {
  @public
    NSUInteger count;
    const id *objects;
}
@end
@implementation NSConstantArray
NOT_COUNTED
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
- (NSUInteger)count {
    return count;
}
- (id)objectAtIndex:(NSUInteger)index {
    CHECK_RANGE(index < count, "the index is beyond the end");
    return objects[index];
}
@end

@interface NSConstantDictionary : NSDictionary {
  @public
    NSUInteger options;
    NSUInteger count;
    const id *keys;
    const id *objects;
}
@end
@implementation NSConstantDictionary
NOT_COUNTED
- (id)copyWithZone:(struct _NSZone *)zone {
    return self;
}
- (NSUInteger)count {
    return count;
}
- (id)objectForKey:(id)key {
    for (NSUInteger index = 0; index < count; index++)
        if ([key isEqual:keys[index]]) return objects[index];
    return nil;
}
- (NSEnumerator *)keyEnumerator {
    return [[(id)CFArrayCreate(NULL, (const void **)keys, (CFIndex)count, &kCFTypeArrayCallBacks) autorelease]
        objectEnumerator];
}
@end
