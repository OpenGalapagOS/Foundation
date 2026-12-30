// SPDX-License-Identifier: Apache-2.0
// The messages of exceptions that CoreFoundation does not have, and assertions.
#import "common.h"
#include <execinfo.h>
#include <objc/objc-exception.h>

#define NAMED(name) NSExceptionName const name = @ #name;
NAMED(NSMallocException)
NAMED(NSObjectInaccessibleException)
NAMED(NSObjectNotAvailableException)
NAMED(NSDestinationInvalidException)
NAMED(NSPortTimeoutException)
NAMED(NSInvalidSendPortException)
NAMED(NSInvalidReceivePortException)
NAMED(NSPortSendException)
NAMED(NSPortReceiveException)
NAMED(NSOldStyleException)
NSString *const NSAssertionHandlerKey = @"NSAssertionHandler";

@implementation NSException (NSCallStack)
- (NSArray *)callStackSymbols {
    NSArray *addresses = [self callStackReturnAddresses];
    NSUInteger count = [addresses count];
    void **frames = malloc((count ? count : 1) * sizeof(void *));
    for (NSUInteger index = 0; index < count; index++)
        frames[index] = (void *)[[addresses objectAtIndex:index] unsignedLongValue];
    char **names = backtrace_symbols(frames, (int)count);
    NSMutableArray *symbols = [NSMutableArray array];
    for (NSUInteger index = 0; names && index < count; index++)
        [symbols addObject:[NSString stringWithUTF8String:names[index]]];
    free(names);
    free(frames);
    return symbols;
}
- (NSUInteger)hash {
    return [[self name] hash];
}
- (BOOL)isEqual:(id)object {
    if (object == self) return YES;
    if (![object isKindOfClass:[NSException class]]) return NO;
    NSString *mine = [self reason], *its = [object reason];
    NSDictionary *more = [self userInfo], *others = [object userInfo];
    return [[self name] isEqual:[object name]] && (mine == its || [mine isEqual:its]) &&
           (more == others || [more isEqual:others]);
}
@end

@implementation NSException (NSExceptionRaisingConveniences)
+ (void)raise:(NSExceptionName)name format:(NSString *)format arguments:(va_list)arguments {
    NSString *reason = [[[NSString alloc] initWithFormat:format arguments:arguments] autorelease];
    [[self exceptionWithName:name reason:reason userInfo:nil] raise];
}
+ (void)raise:(NSExceptionName)name format:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    [self raise:name format:format arguments:arguments];
    va_end(arguments);
}
@end

// CoreFoundation's says what ended the program, and comes after the program's own.
static NSUncaughtExceptionHandler *own;
static objc_uncaught_exception_handler theirs;
static void uncaught(id object) {
    if (own && [object isKindOfClass:[NSException class]]) own(object);
    if (theirs) theirs(object);
}
NSUncaughtExceptionHandler *NSGetUncaughtExceptionHandler(void) { return own; }
void NSSetUncaughtExceptionHandler(NSUncaughtExceptionHandler *handler) {
    static dispatch_once_t once;
    own = handler;
    dispatch_once(&once, ^{ theirs = objc_setUncaughtExceptionHandler(uncaught); });
}

@implementation NSAssertionHandler
+ (NSAssertionHandler *)currentHandler {
    static NSAssertionHandler *handler;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ handler = [[self alloc] init]; });
    return handler;
}
static void failed(NSString *place, NSString *file, NSInteger line, NSString *format, va_list arguments) {
    NSString *reason = format ? [[[NSString alloc] initWithFormat:format arguments:arguments] autorelease] : @"";
    NSLog(@"*** Assertion failure in %@, %@:%ld", place, file, (long)line);
    [[NSException exceptionWithName:NSInternalInconsistencyException reason:reason userInfo:nil] raise];
}
- (void)handleFailureInMethod:(SEL)selector
                       object:(id)object
                         file:(NSString *)file
                   lineNumber:(NSInteger)line
                  description:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    failed([NSString stringWithFormat:@"%c[%s %s]", class_isMetaClass(object_getClass(object)) ? '+' : '-',
                                      class_getName([object class]), sel_getName(selector)],
           file, line, format, arguments);
    va_end(arguments);
}
- (void)handleFailureInFunction:(NSString *)function
                           file:(NSString *)file
                     lineNumber:(NSInteger)line
                    description:(NSString *)format, ... {
    va_list arguments;
    va_start(arguments, format);
    failed(function, file, line, format, arguments);
    va_end(arguments);
}
@end
