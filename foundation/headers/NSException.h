// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
#import <Foundation/NSString.h>
#include <setjmp.h>
@class NSArray<ObjectType>, NSDictionary<KeyType, ObjectType>, NSNumber;
NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSExceptionName const NSGenericException;
FOUNDATION_EXPORT NSExceptionName const NSRangeException;
FOUNDATION_EXPORT NSExceptionName const NSInvalidArgumentException;
FOUNDATION_EXPORT NSExceptionName const NSInternalInconsistencyException;
FOUNDATION_EXPORT NSExceptionName const NSMallocException;
FOUNDATION_EXPORT NSExceptionName const NSObjectInaccessibleException;
FOUNDATION_EXPORT NSExceptionName const NSObjectNotAvailableException;
FOUNDATION_EXPORT NSExceptionName const NSDestinationInvalidException;
FOUNDATION_EXPORT NSExceptionName const NSPortTimeoutException;
FOUNDATION_EXPORT NSExceptionName const NSInvalidSendPortException;
FOUNDATION_EXPORT NSExceptionName const NSInvalidReceivePortException;
FOUNDATION_EXPORT NSExceptionName const NSPortSendException;
FOUNDATION_EXPORT NSExceptionName const NSPortReceiveException;
FOUNDATION_EXPORT NSExceptionName const NSOldStyleException;

@interface NSException : NSObject <NSCopying, NSSecureCoding> {
@private
    NSString *name;
    NSString *reason;
    NSDictionary *userInfo;
    id reserved;
}
+ (NSException *)exceptionWithName:(NSExceptionName)name
                            reason:(nullable NSString *)reason
                          userInfo:(nullable NSDictionary *)userInfo;
- (instancetype)initWithName:(NSExceptionName)name
                      reason:(nullable NSString *)reason
                    userInfo:(nullable NSDictionary *)userInfo NS_DESIGNATED_INITIALIZER;
@property (readonly, copy) NSExceptionName name;
@property (nullable, readonly, copy) NSString *reason;
@property (nullable, readonly, copy) NSDictionary *userInfo;
@property (readonly, copy) NSArray<NSNumber *> *callStackReturnAddresses;
@property (readonly, copy) NSArray<NSString *> *callStackSymbols;
- (void)raise;
@end

@interface NSException (NSExceptionRaisingConveniences)
+ (void)raise:(NSExceptionName)name format:(NSString *)format, ... NS_FORMAT_FUNCTION(2, 3);
+ (void)raise:(NSExceptionName)name format:(NSString *)format arguments:(va_list)arguments NS_FORMAT_FUNCTION(2, 0);
@end

typedef void NSUncaughtExceptionHandler(NSException *exception);
FOUNDATION_EXPORT NSUncaughtExceptionHandler *_Nullable NSGetUncaughtExceptionHandler(void);
FOUNDATION_EXPORT void NSSetUncaughtExceptionHandler(NSUncaughtExceptionHandler *_Nullable handler);

// From before @try.
#define NS_DURING @try {
#define NS_HANDLER } @catch (NSException *localException) {
#define NS_ENDHANDLER }
#define NS_VALUERETURN(value, type) return (value)
#ifndef NS_VOIDRETURN
#define NS_VOIDRETURN return
#endif

@interface NSAssertionHandler : NSObject {
@private
    void *_reserved;
}
@property (class, readonly, strong) NSAssertionHandler *currentHandler;
- (void)handleFailureInMethod:(SEL)selector
                       object:(id)object
                         file:(NSString *)file
                   lineNumber:(NSInteger)line
                  description:(nullable NSString *)format, ... NS_FORMAT_FUNCTION(5, 6);
- (void)handleFailureInFunction:(NSString *)function
                           file:(NSString *)file
                     lineNumber:(NSInteger)line
                    description:(nullable NSString *)format, ... NS_FORMAT_FUNCTION(4, 5);
@end
FOUNDATION_EXPORT NSString *const NSAssertionHandlerKey;

#if !defined(NS_BLOCK_ASSERTIONS)
#define NSAssert(condition, text, ...) \
    do { \
        if (__builtin_expect(!(condition), 0)) \
            [[NSAssertionHandler currentHandler] handleFailureInMethod:_cmd \
                                                                object:self \
                                                                  file:@__FILE__ \
                                                            lineNumber:__LINE__ \
                                                           description:(text), ##__VA_ARGS__]; \
    } while (0)
#define NSCAssert(condition, text, ...) \
    do { \
        if (__builtin_expect(!(condition), 0)) \
            [[NSAssertionHandler currentHandler] \
                handleFailureInFunction:[NSString stringWithUTF8String:__PRETTY_FUNCTION__] \
                                   file:@__FILE__ \
                             lineNumber:__LINE__ \
                            description:(text), ##__VA_ARGS__]; \
    } while (0)
#else
#define NSAssert(condition, text, ...) do {} while (0)
#define NSCAssert(condition, text, ...) do {} while (0)
#endif
#define NSAssert1(condition, text, a) NSAssert((condition), (text), (a))
#define NSAssert2(condition, text, a, b) NSAssert((condition), (text), (a), (b))
#define NSAssert3(condition, text, a, b, c) NSAssert((condition), (text), (a), (b), (c))
#define NSAssert4(condition, text, a, b, c, d) NSAssert((condition), (text), (a), (b), (c), (d))
#define NSAssert5(condition, text, a, b, c, d, e) NSAssert((condition), (text), (a), (b), (c), (d), (e))
#define NSCAssert1(condition, text, a) NSCAssert((condition), (text), (a))
#define NSCAssert2(condition, text, a, b) NSCAssert((condition), (text), (a), (b))
#define NSCAssert3(condition, text, a, b, c) NSCAssert((condition), (text), (a), (b), (c))
#define NSCAssert4(condition, text, a, b, c, d) NSCAssert((condition), (text), (a), (b), (c), (d))
#define NSCAssert5(condition, text, a, b, c, d, e) NSCAssert((condition), (text), (a), (b), (c), (d), (e))
#define NSParameterAssert(condition) NSAssert((condition), @"Invalid parameter not satisfying: %@", @#condition)
#define NSCParameterAssert(condition) NSCAssert((condition), @"Invalid parameter not satisfying: %@", @#condition)

NS_ASSUME_NONNULL_END
