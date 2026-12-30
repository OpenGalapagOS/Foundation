// SPDX-License-Identifier: Apache-2.0
// Sets of characters.
#include "classes.h"

CF_PRIVATE Boolean __CFCharacterSetIsMutable(CFCharacterSetRef set);

@implementation NSCharacterSet
- (BOOL)longCharacterIsMember:(UTF32Char)character {
    ABSTRACT;
}
- (BOOL)characterIsMember:(unichar)character {
    return [self longCharacterIsMember:character];
}
- (BOOL)hasMemberInPlane:(uint8_t)plane {
    for (UTF32Char character = (UTF32Char)plane << 16; character < (UTF32Char)(plane + 1) << 16; character++)
        if ([self longCharacterIsMember:character]) return YES;
    return NO;
}

// The same characters as a set of CoreFoundation's own.
static CFMutableCharacterSetRef copied(NSCharacterSet *set) {
    CFMutableCharacterSetRef copy = CFCharacterSetCreateMutable(NULL);
    for (UTF32Char character = 0, start = 0; character <= 0x110000; character++) {
        if (character < 0x110000 && [set longCharacterIsMember:character]) continue;
        if (character > start) CFCharacterSetAddCharactersInRange(copy, CFRangeMake(start, character - start));
        start = character + 1;
    }
    return copy;
}
- (NSCharacterSet *)invertedSet {
    CFMutableCharacterSetRef copy = copied(self);
    CFCharacterSetInvert(copy);
    return [(id)copy autorelease];
}
- (NSData *)bitmapRepresentation {
    return [(id)[self _retainedBitmapRepresentation] autorelease];
}
- (CFDataRef)_retainedBitmapRepresentation {
    CFCharacterSetRef copy = copied(self);
    CFDataRef bitmap = CFCharacterSetCreateBitmapRepresentation(NULL, copy);
    CFRelease(copy);
    return bitmap;
}
- (CFCharacterSetRef)_expandedCFCharacterSet {
    return NULL;
}

- (CFTypeID)_cfTypeID {
    return CFCharacterSetGetTypeID();
}
- (NSUInteger)hash {
    return [[self bitmapRepresentation] hash];
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFCharacterSetGetTypeID()) &&
                              [[self bitmapRepresentation] isEqual:[object bitmapRepresentation]]);
}
- (id)copyWithZone:(struct _NSZone *)zone {
    CFCharacterSetRef characters = copied(self), copy = CFCharacterSetCreateCopy(NULL, characters);
    CFRelease(characters);
    return (id)copy;
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)copied(self);
}
@end

@implementation NSMutableCharacterSet
- (void)addCharactersInRange:(NSRange)range {
    ABSTRACT;
}
- (void)addCharactersInString:(NSString *)string {
    ABSTRACT;
}
- (void)removeCharactersInRange:(NSRange)range {
    ABSTRACT;
}
- (void)removeCharactersInString:(NSString *)string {
    ABSTRACT;
}
- (void)formIntersectionWithCharacterSet:(NSCharacterSet *)set {
    ABSTRACT;
}
- (void)formUnionWithCharacterSet:(NSCharacterSet *)set {
    ABSTRACT;
}
- (void)invert {
    ABSTRACT;
}
@end

@interface __NSCFCharacterSet : NSMutableCharacterSet
@end
#define SET ((CFCharacterSetRef)self)
#define CHANGING ((CFMutableCharacterSetRef)self)
#define CHANGE CHECK(__CFCharacterSetIsMutable(SET), "the set can not change")
#define RANGE(range) CFRangeMake((CFIndex)(range).location, (CFIndex)(range).length)

@implementation __NSCFCharacterSet
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSString *)description {
    return [(id)CFCopyDescription(SET) autorelease];
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return (id)CFCharacterSetCreateCopy(NULL, SET);
}
- (id)mutableCopyWithZone:(struct _NSZone *)zone {
    return (id)CFCharacterSetCreateMutableCopy(NULL, SET);
}
- (BOOL)longCharacterIsMember:(UTF32Char)character {
    return CFCharacterSetIsLongCharacterMember(SET, character);
}
- (BOOL)hasMemberInPlane:(uint8_t)plane {
    return CFCharacterSetHasMemberInPlane(SET, plane);
}
- (NSCharacterSet *)invertedSet {
    return [(id)CFCharacterSetCreateInvertedSet(NULL, SET) autorelease];
}
- (CFDataRef)_retainedBitmapRepresentation {
    return CFCharacterSetCreateBitmapRepresentation(NULL, SET);
}
- (void)addCharactersInRange:(NSRange)range {
    CHANGE;
    CFCharacterSetAddCharactersInRange(CHANGING, RANGE(range));
}
- (void)addCharactersInString:(NSString *)string {
    CHANGE;
    CHECK(string, "there is no string");
    CFCharacterSetAddCharactersInString(CHANGING, (CFStringRef)string);
}
- (void)removeCharactersInRange:(NSRange)range {
    CHANGE;
    CFCharacterSetRemoveCharactersInRange(CHANGING, RANGE(range));
}
- (void)removeCharactersInString:(NSString *)string {
    CHANGE;
    CHECK(string, "there is no string");
    CFCharacterSetRemoveCharactersInString(CHANGING, (CFStringRef)string);
}
- (void)formIntersectionWithCharacterSet:(NSCharacterSet *)set {
    CHANGE;
    CHECK(set, "there is no other set");
    CFCharacterSetIntersect(CHANGING, (CFCharacterSetRef)set);
}
- (void)formUnionWithCharacterSet:(NSCharacterSet *)set {
    CHANGE;
    CHECK(set, "there is no other set");
    CFCharacterSetUnion(CHANGING, (CFCharacterSetRef)set);
}
- (void)invert {
    CHANGE;
    CFCharacterSetInvert(CHANGING);
}
@end
