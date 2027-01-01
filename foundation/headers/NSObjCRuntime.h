// SPDX-License-Identifier: Apache-2.0
// Names every other header uses, and the names of classes and messages as text.
#include <TargetConditionals.h>
#include <CoreFoundation/CFAvailability.h>
#include <CoreFoundation/CFBase.h>
#include <float.h>
#include <limits.h>
#include <math.h>
#include <os/availability.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#if defined(__OBJC__)
#import <objc/NSObjCRuntime.h>
#import <objc/objc.h>
#endif

#if defined(__cplusplus)
#define FOUNDATION_EXTERN extern "C"
#else
#define FOUNDATION_EXTERN extern
#endif
#define FOUNDATION_EXPORT FOUNDATION_EXTERN
#define FOUNDATION_IMPORT FOUNDATION_EXTERN
#define FOUNDATION_STATIC_INLINE static __inline__
#define FOUNDATION_EXTERN_INLINE extern __inline__
#define NS_INLINE static __inline__ __attribute__((always_inline))

#define NS_ASSUME_NONNULL_BEGIN _Pragma("clang assume_nonnull begin")
#define NS_ASSUME_NONNULL_END _Pragma("clang assume_nonnull end")

#define NS_ENUM(...) CF_ENUM(__VA_ARGS__)
#define NS_CLOSED_ENUM(...) CF_CLOSED_ENUM(__VA_ARGS__)
#define NS_OPTIONS(type, name) CF_OPTIONS(type, name)
#define NS_ERROR_ENUM(...) CF_ERROR_ENUM(__VA_ARGS__)
#define NS_TYPED_ENUM CF_TYPED_ENUM
#define NS_TYPED_EXTENSIBLE_ENUM CF_TYPED_EXTENSIBLE_ENUM
#define NS_STRING_ENUM CF_STRING_ENUM
#define NS_EXTENSIBLE_STRING_ENUM CF_EXTENSIBLE_STRING_ENUM
#define NS_SWIFT_NAME(name) CF_SWIFT_NAME(name)
#define NS_REFINED_FOR_SWIFT CF_REFINED_FOR_SWIFT
#define NS_SWIFT_UNAVAILABLE(message) CF_SWIFT_UNAVAILABLE(message)
#define NS_SWIFT_BRIDGED_TYPEDEF CF_SWIFT_BRIDGED_TYPEDEF
#define NS_SWIFT_SENDABLE CF_SWIFT_SENDABLE
#define NS_SWIFT_NOTHROW __attribute__((swift_error(none)))
#define NS_SWIFT_NONSENDABLE CF_SWIFT_NONSENDABLE
#define NS_SWIFT_UI_ACTOR CF_SWIFT_UI_ACTOR

#define NS_FORMAT_FUNCTION(string, first) __attribute__((format(__NSString__, string, first)))
#define NS_FORMAT_ARGUMENT(number) __attribute__((format_arg(number)))
#define NS_REQUIRES_NIL_TERMINATION __attribute__((sentinel(0, 1)))
#define NS_RETURNS_RETAINED __attribute__((ns_returns_retained))
#define NS_RELEASES_ARGUMENT __attribute__((ns_consumed))
#define NS_REPLACES_RECEIVER __attribute__((ns_consumes_self)) NS_RETURNS_RETAINED
#define NS_RETURNS_NOT_RETAINED __attribute__((ns_returns_not_retained))
#define NS_RETURNS_INNER_POINTER __attribute__((objc_returns_inner_pointer))
#if __has_feature(objc_arc)
#define NS_AUTOMATED_REFCOUNT_UNAVAILABLE \
    __attribute__((unavailable("not available in automatic reference counting mode")))
#else
#define NS_AUTOMATED_REFCOUNT_UNAVAILABLE
#endif
#define NS_CONSUMED __attribute__((ns_consumed))
#define NS_CONSUMES_SELF __attribute__((ns_consumes_self))
#define NS_NOESCAPE __attribute__((noescape))
#define NS_WARN_UNUSED_RESULT __attribute__((warn_unused_result))
#define NS_REQUIRES_SUPER __attribute__((objc_requires_super))
#define NS_ROOT_CLASS __attribute__((objc_root_class))
#define NS_UNAVAILABLE UNAVAILABLE_ATTRIBUTE
#define NS_NORETURN __attribute__((noreturn))
#define NS_VALID_UNTIL_END_OF_SCOPE __attribute__((objc_precise_lifetime))
#ifndef NS_DESIGNATED_INITIALIZER
#define NS_DESIGNATED_INITIALIZER __attribute__((objc_designated_initializer))
#endif
#if __has_feature(objc_arc)
#define NS_VOIDRETURN return (__bridge void)0
#endif

#ifndef MIN
#define MIN(a, b) ({ __typeof__(a) a_ = (a); __typeof__(b) b_ = (b); a_ < b_ ? a_ : b_; })
#define MAX(a, b) ({ __typeof__(a) a_ = (a); __typeof__(b) b_ = (b); a_ < b_ ? b_ : a_; })
#endif
#ifndef ABS
#define ABS(a) ({ __typeof__(a) a_ = (a); a_ < 0 ? -a_ : a_; })
#endif

#if !defined(NSINTEGER_DEFINED)
#define NSINTEGER_DEFINED 1
typedef long NSInteger;
typedef unsigned long NSUInteger;
#define NSIntegerMax LONG_MAX
#define NSIntegerMin LONG_MIN
#define NSUIntegerMax ULONG_MAX
#endif
static const NSInteger NSNotFound = NSIntegerMax;

typedef NS_CLOSED_ENUM(NSInteger, NSComparisonResult) {
    NSOrderedAscending = -1L,
    NSOrderedSame,
    NSOrderedDescending
};

typedef NS_OPTIONS(NSUInteger, NSEnumerationOptions) {
    NSEnumerationConcurrent = 1UL << 0,
    NSEnumerationReverse = 1UL << 1
};

typedef NS_OPTIONS(NSUInteger, NSSortOptions) {
    NSSortConcurrent = 1UL << 0,
    NSSortStable = 1UL << 4
};

typedef NS_ENUM(NSInteger, NSQualityOfService) {
    NSQualityOfServiceUserInteractive = 0x21,
    NSQualityOfServiceUserInitiated = 0x19,
    NSQualityOfServiceUtility = 0x11,
    NSQualityOfServiceBackground = 0x09,
    NSQualityOfServiceDefault = -1
};

#if defined(__OBJC__)
@class NSString, Protocol;

NS_ASSUME_NONNULL_BEGIN

typedef NSString *NSExceptionName NS_TYPED_EXTENSIBLE_ENUM;
typedef NSString *NSRunLoopMode NS_TYPED_EXTENSIBLE_ENUM;
typedef NSComparisonResult (^NSComparator)(id first, id second);

FOUNDATION_EXPORT double NSFoundationVersionNumber;

FOUNDATION_EXPORT NSString *NSStringFromSelector(SEL selector);
FOUNDATION_EXPORT SEL NSSelectorFromString(NSString *name);
FOUNDATION_EXPORT NSString *NSStringFromClass(Class aClass);
FOUNDATION_EXPORT Class _Nullable NSClassFromString(NSString *name);
FOUNDATION_EXPORT NSString *NSStringFromProtocol(Protocol *protocol);
FOUNDATION_EXPORT Protocol *_Nullable NSProtocolFromString(NSString *name);
FOUNDATION_EXPORT const char *NSGetSizeAndAlignment(const char *type, NSUInteger *_Nullable size,
                                                   NSUInteger *_Nullable alignment);

FOUNDATION_EXPORT void NSLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
FOUNDATION_EXPORT void NSLogv(NSString *format, va_list arguments) NS_FORMAT_FUNCTION(1, 0);

NS_ASSUME_NONNULL_END
#endif
