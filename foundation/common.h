// SPDX-License-Identifier: Apache-2.0
// What the files of Foundation have in common.
#import <Foundation/Foundation.h>
#include <objc/runtime.h>

// CoreFoundation's, for this library alone.
extern void _CFObjectThrow(NSString *name, id object, SEL message, const char *why) __attribute__((noreturn, cold));
extern CFStringRef _CFStringCreateWithFormatAndArgumentsAux2(
    CFAllocatorRef, CFStringRef (*describe)(void *, const void *),
    CFStringRef (*describeInContext)(void *, const void *, const void *, bool, bool *), CFDictionaryRef options,
    CFStringRef format, va_list arguments);

#define ABSTRACT _CFObjectThrow(NSInvalidArgumentException, self, _cmd, "the class leaves it to its subclasses")
#define CHECK(condition, why) \
    do { if (!(condition)) _CFObjectThrow(NSInvalidArgumentException, self, _cmd, why); } while (0)
#define CHECK_RANGE(range, end) \
    do { \
        if ((range).location > (end) || (range).length > (end) - (range).location) \
            _CFObjectThrow(NSRangeException, self, _cmd, "the range is beyond the end"); \
    } while (0)
#define CHECK_INDEX(index, length) \
    do { \
        if ((index) >= (length)) _CFObjectThrow(NSRangeException, self, _cmd, "the index is beyond the end"); \
    } while (0)
#define CF_RANGE(range) CFRangeMake((CFIndex)(range).location, (CFIndex)(range).length)

// What `alloc` gives for a class that only stands for others. The object that `init` gives takes its place.
#define PLACEHOLDERS(Fixed, Changing, Placeholder) \
    + (id)allocWithZone:(NSZone *)zone { \
        static Placeholder *places[2]; \
        static dispatch_once_t once; \
        if (self != [Fixed class] && self != [Changing class]) return class_createInstance(self, 0); \
        dispatch_once(&once, ^{ \
            places[0] = class_createInstance([Placeholder class], 0); \
            places[1] = class_createInstance([Placeholder class], 0); \
            places[1]->changing = YES; \
        }); \
        return places[self == [Changing class]]; \
    }
#define PLACEHOLDER \
    - (id)retain { return self; } \
    - (oneway void)release {} \
    - (id)autorelease { return self; } \
    - (NSUInteger)retainCount { return NSUIntegerMax; }

// `alloc` gives an object of the class that does the work.
#define CLUSTER(Fixed, FixedMade, Changing, ChangingMade) \
    + (id)allocWithZone:(NSZone *)zone { \
        return class_createInstance(self == [Fixed class]      ? [FixedMade class] \
                                    : self == [Changing class] ? [ChangingMade class] : self, 0); \
    }

// Room for the objects of a collection, on the way from one to another.
static inline id *_NSRoom(NSUInteger count) { return malloc((count ? count : 1) * sizeof(id)); }

// The objects of a call that ends with nil.
__attribute__((visibility("hidden"))) id *_NSGather(id first, va_list rest, NSUInteger *count);
#define GATHER(first, objects, count) \
    NSUInteger count; \
    va_list rest_; \
    va_start(rest_, first); \
    id *objects = _NSGather(first, rest_, &count); \
    va_end(rest_)

// Puts objects in order, and leaves equal ones as they were.
__attribute__((visibility("hidden"))) void _NSSort(id *objects, NSUInteger count, NSComparator comparator);

// Text of what a collection holds, as a property list of old.
__attribute__((visibility("hidden"))) void _NSWrite(NSMutableString *text, id object, id locale, NSUInteger level);
__attribute__((visibility("hidden"))) void _NSIndent(NSMutableString *text, NSUInteger level);

@interface NSURL (CoreFoundation)
- (instancetype)_initWithURL:(CFURLRef)url;
@end

// What is left of a stream, and all of this into one. The length, or 0 where it failed.
extern NSData *_NSDataOfStream(NSInputStream *stream, NSError **error);
extern NSInteger _NSDataToStream(NSData *data, NSOutputStream *stream, NSError **error);
