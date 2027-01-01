// SPDX-License-Identifier: Apache-2.0
// The messages that CoreFoundation sends to an object that is not a value of its own, and the classes that
// answer them. Foundation's headers say more of these classes; what is here is what CoreFoundation needs.
#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach_types.h>
#include <objc/NSObject.h>
#include <objc/objc-exception.h>
#include <objc/runtime.h>

typedef unsigned short unichar;
typedef double NSTimeInterval;
typedef struct _NSRange { NSUInteger location, length; } NSRange;
CF_INLINE NSRange NSMakeRange(NSUInteger location, NSUInteger length) { return (NSRange){location, length}; }
#define NSNotFound NSIntegerMax

// What these name is CoreFoundation's number for the same thing.
typedef NSUInteger NSStringCompareOptions, NSCalendarUnit, NSTimeZoneNameStyle;
// But for this one: a string compares equal characters as equal, and CoreFoundation the numbers of them.
enum { NSLiteralSearch = 2 };
typedef NSInteger NSComparisonResult;

typedef struct {
    unsigned long state;
    id __unsafe_unretained *itemsPtr;
    unsigned long *mutationsPtr;
    unsigned long extra[5];
} NSFastEnumerationState;

@class NSArray, NSData, NSDate, NSDictionary, NSEnumerator, NSLocale, NSTimeZone;

@protocol NSCopying
- (id)copyWithZone:(struct _NSZone *)zone;
@end
@protocol NSMutableCopying
- (id)mutableCopyWithZone:(struct _NSZone *)zone;
@end
@protocol NSFastEnumeration
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state
                                  objects:(id __unsafe_unretained[])objects
                                    count:(NSUInteger)count;
@end

@interface NSObject (CoreFoundation)
- (CFTypeID)_cfTypeID;
- (CFStringRef)_copyDescription;
- (id)copyWithZone:(struct _NSZone *)zone;
- (id)mutableCopyWithZone:(struct _NSZone *)zone;
- (CFMutableDictionaryRef)_cfMutableCopy;
@end

// A value of CoreFoundation that is of no other class.
@interface __NSCFType : NSObject
@end

@interface NSString : NSObject <NSCopying, NSMutableCopying>
- (NSUInteger)length;
- (unichar)characterAtIndex:(NSUInteger)index;
- (void)getCharacters:(unichar *)buffer range:(NSRange)range;
- (NSString *)substringFromIndex:(NSUInteger)from;
- (NSString *)substringToIndex:(NSUInteger)to;
- (NSString *)substringWithRange:(NSRange)range;
- (NSString *)stringByAppendingString:(NSString *)string;
- (NSComparisonResult)compare:(NSString *)string;
- (BOOL)isEqualToString:(NSString *)string;
- (BOOL)hasPrefix:(NSString *)string;
- (BOOL)hasSuffix:(NSString *)string;
- (NSRange)rangeOfString:(NSString *)string;
- (NSString *)uppercaseString;
- (NSString *)lowercaseString;
- (const char *)UTF8String;
- (int)intValue;
- (double)doubleValue;
- (void)getLineStart:(NSUInteger *)start end:(NSUInteger *)end contentsEnd:(NSUInteger *)contents
            forRange:(NSRange)range;
- (void)getParagraphStart:(NSUInteger *)start end:(NSUInteger *)end contentsEnd:(NSUInteger *)contents
                 forRange:(NSRange)range;
- (Boolean)_encodingCantBeStoredInEightBitCFString;
- (Boolean)_getCString:(char *)buffer maxLength:(NSUInteger)length encoding:(CFStringEncoding)encoding;
- (CFStringEncoding)_fastestEncodingInCFStringEncoding;
- (CFStringEncoding)_smallestEncodingInCFStringEncoding;
- (CFStringRef)_createSubstringWithRange:(NSRange)range;
- (const unichar *)_fastCharacterContents;
- (const char *)_fastCStringContents:(BOOL)terminated;
@end

@interface NSMutableString : NSString
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string;
- (void)appendString:(NSString *)string;
- (void)appendCharacters:(const unichar *)characters length:(NSUInteger)length;
- (void)insertString:(NSString *)string atIndex:(NSUInteger)index;
- (void)deleteCharactersInRange:(NSRange)range;
- (void)setString:(NSString *)string;
- (NSUInteger)replaceOccurrencesOfString:(NSString *)target withString:(NSString *)replacement
                                 options:(NSStringCompareOptions)options range:(NSRange)range;
- (void)_cfAppendCString:(const unsigned char *)string length:(NSInteger)length;
- (void)_cfCapitalize:(const void *)locale;
- (void)_cfLowercase:(const void *)locale;
- (void)_cfUppercase:(const void *)locale;
- (void)_cfNormalize:(CFStringNormalizationForm)form;
- (void)_cfPad:(CFStringRef)string length:(uint32_t)length padIndex:(uint32_t)index;
- (void)_cfTrim:(CFStringRef)string;
- (void)_cfTrimWS;
@end

@interface NSArray : NSObject <NSCopying, NSMutableCopying, NSFastEnumeration>
+ (instancetype)arrayWithObjects:(const id __unsafe_unretained[])objects count:(NSUInteger)count;
- (NSUInteger)count;
- (id)objectAtIndex:(NSUInteger)index;
- (id)objectAtIndexedSubscript:(NSUInteger)index;
- (id)firstObject;
- (id)lastObject;
- (BOOL)containsObject:(id)object;
- (NSUInteger)indexOfObject:(id)object;
- (BOOL)isEqualToArray:(NSArray *)array;
- (void)getObjects:(id __unsafe_unretained *)objects range:(NSRange)range;
- (NSEnumerator *)objectEnumerator;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained *)objects
                                    count:(NSUInteger)count;
@end

@interface NSMutableArray : NSArray
- (void)insertObject:(id)object atIndex:(NSUInteger)index;
- (void)removeObjectAtIndex:(NSUInteger)index;
- (void)addObject:(id)object;
- (void)removeLastObject;
- (void)replaceObjectAtIndex:(NSUInteger)index withObject:(id)object;
- (void)exchangeObjectAtIndex:(NSUInteger)index withObjectAtIndex:(NSUInteger)other;
- (void)removeAllObjects;
- (void)replaceObjectsInRange:(NSRange)range withObjects:(const id __unsafe_unretained *)objects
                        count:(NSUInteger)count;
- (void)setObject:(id)object atIndex:(NSUInteger)index;
- (void)setObject:(id)object atIndexedSubscript:(NSUInteger)index;
@end

@interface NSDictionary : NSObject <NSCopying, NSMutableCopying, NSFastEnumeration>
+ (instancetype)dictionaryWithObjects:(const id __unsafe_unretained[])objects
                              forKeys:(const id __unsafe_unretained[])keys count:(NSUInteger)count;
- (NSUInteger)count;
- (id)objectForKey:(id)key;
- (id)objectForKeyedSubscript:(id)key;
- (NSEnumerator *)keyEnumerator;
- (NSEnumerator *)objectEnumerator;
- (NSArray *)allKeys;
- (NSArray *)allValues;
- (BOOL)isEqualToDictionary:(NSDictionary *)dictionary;
- (BOOL)containsKey:(id)key;
- (BOOL)containsObject:(id)object;
- (NSUInteger)countForKey:(id)key;
- (NSUInteger)countForObject:(id)object;
- (void)getObjects:(id __unsafe_unretained *)objects andKeys:(id __unsafe_unretained *)keys;
- (void)enumerateKeysAndObjectsWithOptions:(NSUInteger)options
                                usingBlock:(void (^)(id key, id object, BOOL *stop))block;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained *)objects
                                    count:(NSUInteger)count;
- (Boolean)__getValue:(id __unsafe_unretained *)value forKey:(id)key;
- (void)__apply:(void (*)(const void *, const void *, void *))function context:(void *)context;
@end

@interface NSMutableDictionary : NSDictionary
- (void)setObject:(id)object forKey:(id)key;
- (void)setObject:(id)object forKeyedSubscript:(id)key;
- (void)removeObjectForKey:(id)key;
- (void)removeAllObjects;
- (void)replaceObject:(id)object forKey:(id)key;
- (void)__addObject:(id)object forKey:(id)key;
- (void)__setObject:(id)object forKey:(id)key;
@end

@interface NSSet : NSObject <NSCopying, NSMutableCopying, NSFastEnumeration>
- (NSUInteger)count;
- (id)member:(id)object;
- (NSEnumerator *)objectEnumerator;
- (NSArray *)allObjects;
- (BOOL)isEqualToSet:(NSSet *)set;
- (BOOL)containsObject:(id)object;
- (NSUInteger)countForObject:(id)object;
- (void)getObjects:(id __unsafe_unretained *)objects;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained *)objects
                                    count:(NSUInteger)count;
- (Boolean)__getValue:(id __unsafe_unretained *)value forObj:(id)object;
- (void)__applyValues:(void (*)(const void *, void *))function context:(void *)context;
@end

@interface NSMutableSet : NSSet
- (void)addObject:(id)object;
- (void)removeObject:(id)object;
- (void)removeAllObjects;
- (void)replaceObject:(id)object;
- (void)setObject:(id)object;
@end

@interface NSEnumerator : NSObject <NSFastEnumeration>
- (id)nextObject;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)state objects:(id __unsafe_unretained *)objects
                                    count:(NSUInteger)count;
@end

@interface NSData : NSObject <NSCopying, NSMutableCopying>
- (NSUInteger)length;
- (const void *)bytes;
- (void)getBytes:(void *)buffer range:(NSRange)range;
- (BOOL)isEqualToData:(NSData *)data;
@end

@interface NSMutableData : NSData
- (void *)mutableBytes;
- (void)setLength:(NSUInteger)length;
- (void)increaseLengthBy:(NSUInteger)length;
- (void)appendBytes:(const void *)bytes length:(NSUInteger)length;
- (void)replaceBytesInRange:(NSRange)range withBytes:(const void *)bytes length:(NSUInteger)length;
@end

@interface NSDate : NSObject <NSCopying>
- (NSTimeInterval)timeIntervalSinceReferenceDate;
- (NSTimeInterval)timeIntervalSinceDate:(NSDate *)date;
- (NSComparisonResult)compare:(NSDate *)date;
@end

@interface NSNull : NSObject <NSCopying>
+ (NSNull *)null;
@end

@interface NSException : NSObject <NSCopying> {
    NSString *name;
    NSString *reason;
    NSDictionary *userInfo;
    CFArrayRef addresses;
}
+ (NSException *)exceptionWithName:(NSString *)name reason:(NSString *)reason userInfo:(NSDictionary *)userInfo;
- (instancetype)initWithName:(NSString *)name reason:(NSString *)reason userInfo:(NSDictionary *)userInfo;
- (NSString *)name;
- (NSString *)reason;
- (NSDictionary *)userInfo;
- (NSArray *)callStackReturnAddresses;
- (void)raise;
@end
CF_EXPORT NSString *const NSGenericException;
CF_EXPORT NSString *const NSRangeException;
CF_EXPORT NSString *const NSInvalidArgumentException;
CF_EXPORT NSString *const NSInternalInconsistencyException;

@interface NSValue : NSObject <NSCopying>
- (const char *)objCType;
- (void)getValue:(void *)value;
@end

@interface NSNumber : NSValue
+ (NSNumber *)numberWithChar:(char)value;
+ (NSNumber *)numberWithUnsignedChar:(unsigned char)value;
+ (NSNumber *)numberWithShort:(short)value;
+ (NSNumber *)numberWithUnsignedShort:(unsigned short)value;
+ (NSNumber *)numberWithInt:(int)value;
+ (NSNumber *)numberWithUnsignedInt:(unsigned int)value;
+ (NSNumber *)numberWithLong:(long)value;
+ (NSNumber *)numberWithUnsignedLong:(unsigned long)value;
+ (NSNumber *)numberWithLongLong:(long long)value;
+ (NSNumber *)numberWithUnsignedLongLong:(unsigned long long)value;
+ (NSNumber *)numberWithFloat:(float)value;
+ (NSNumber *)numberWithDouble:(double)value;
+ (NSNumber *)numberWithBool:(BOOL)value;
+ (NSNumber *)numberWithInteger:(NSInteger)value;
+ (NSNumber *)numberWithUnsignedInteger:(NSUInteger)value;
- (char)charValue;
- (unsigned char)unsignedCharValue;
- (short)shortValue;
- (unsigned short)unsignedShortValue;
- (int)intValue;
- (unsigned int)unsignedIntValue;
- (long)longValue;
- (unsigned long)unsignedLongValue;
- (long long)longLongValue;
- (unsigned long long)unsignedLongLongValue;
- (float)floatValue;
- (double)doubleValue;
- (BOOL)boolValue;
- (NSInteger)integerValue;
- (NSUInteger)unsignedIntegerValue;
- (NSComparisonResult)compare:(NSNumber *)number;
- (BOOL)isEqualToNumber:(NSNumber *)number;
- (CFNumberType)_cfNumberType;
- (Boolean)_getValue:(void *)value forType:(CFNumberType)type;
- (CFComparisonResult)_reverseCompare:(NSNumber *)number;
@end

// The classes below have only the messages that CoreFoundation sends. Foundation is to write them.

@interface NSAttributedString : NSObject <NSCopying, NSMutableCopying>
- (NSUInteger)length;
- (NSString *)string;
- (BOOL)isEqualToAttributedString:(NSAttributedString *)other;
- (NSAttributedString *)attributedSubstringFromRange:(NSRange)range;
- (CFAttributedStringRef)_createAttributedSubstringWithRange:(NSRange)range;
- (NSDictionary *)attributesAtIndex:(NSUInteger)index effectiveRange:(NSRange *)range;
- (NSDictionary *)attributesAtIndex:(NSUInteger)index longestEffectiveRange:(NSRange *)range
                            inRange:(NSRange)limit;
- (id)attribute:(NSString *)name atIndex:(NSUInteger)index effectiveRange:(NSRange *)range;
- (id)attribute:(NSString *)name atIndex:(NSUInteger)index longestEffectiveRange:(NSRange *)range
        inRange:(NSRange)limit;
@end

@interface NSMutableAttributedString : NSAttributedString
- (NSMutableString *)mutableString;
- (void)addAttribute:(NSString *)name value:(id)value range:(NSRange)range;
- (void)addAttributes:(NSDictionary *)attributes range:(NSRange)range;
- (void)removeAttribute:(NSString *)name range:(NSRange)range;
- (void)setAttributes:(NSDictionary *)attributes range:(NSRange)range;
- (void)replaceCharactersInRange:(NSRange)range withAttributedString:(NSAttributedString *)string;
- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)string;
- (void)beginEditing;
- (void)endEditing;
@end

@interface NSCharacterSet : NSObject <NSCopying, NSMutableCopying>
- (BOOL)characterIsMember:(unichar)character;
- (NSData *)bitmapRepresentation;
- (BOOL)hasMemberInPlane:(uint8_t)plane;
- (BOOL)longCharacterIsMember:(UTF32Char)character;
- (NSCharacterSet *)invertedSet;
- (CFCharacterSetRef)_expandedCFCharacterSet;
- (CFDataRef)_retainedBitmapRepresentation;
@end

@interface NSMutableCharacterSet : NSCharacterSet
- (void)addCharactersInRange:(NSRange)range;
- (void)addCharactersInString:(NSString *)string;
- (void)removeCharactersInRange:(NSRange)range;
- (void)removeCharactersInString:(NSString *)string;
- (void)formIntersectionWithCharacterSet:(NSCharacterSet *)set;
- (void)formUnionWithCharacterSet:(NSCharacterSet *)set;
- (void)invert;
@end

@interface NSCalendar : NSObject <NSCopying>
- (NSLocale *)locale;
- (NSTimeZone *)timeZone;
- (NSString *)calendarIdentifier;
- (NSUInteger)firstWeekday;
- (NSUInteger)minimumDaysInFirstWeek;
- (void)setFirstWeekday:(NSUInteger)day;
- (void)setMinimumDaysInFirstWeek:(NSUInteger)days;
- (void)setLocale:(NSLocale *)locale;
- (void)setTimeZone:(NSTimeZone *)zone;
- (Boolean)_addComponents:(CFAbsoluteTime *)time :(CFOptionFlags)options :(const unsigned char *)description
                         :(va_list)arguments;
- (Boolean)_composeAbsoluteTime:(CFAbsoluteTime *)time :(const unsigned char *)description :(va_list)arguments;
- (Boolean)_decomposeAbsoluteTime:(CFAbsoluteTime)time :(const unsigned char *)description :(va_list)arguments;
- (Boolean)_diffComponents:(CFAbsoluteTime)start :(CFAbsoluteTime)end :(CFOptionFlags)options
                          :(const unsigned char *)description :(va_list)arguments;
- (Boolean)_rangeOfUnit:(NSCalendarUnit)unit startTime:(CFAbsoluteTime *)start interval:(CFTimeInterval *)interval
                  forAT:(CFAbsoluteTime)time;
- (CFIndex)_ordinalityOfUnit:(NSCalendarUnit)unit inUnit:(NSCalendarUnit)bigger forAT:(CFAbsoluteTime)time;
- (CFRange)_maximumRangeOfUnit:(NSCalendarUnit)unit;
- (CFRange)_minimumRangeOfUnit:(NSCalendarUnit)unit;
- (CFRange)_rangeOfUnit:(NSCalendarUnit)unit inUnit:(NSCalendarUnit)bigger forAT:(CFAbsoluteTime)time;
- (CFDateRef)_copyGregorianStartDate;
- (CFLocaleRef)_copyLocale;
- (CFTimeZoneRef)_copyTimeZone;
- (void)_setGregorianStartDate:(NSDate *)date;
@end

@interface NSError : NSObject <NSCopying> {
    void *_reserved;
    NSInteger _code;
    NSString *_domain;
    NSDictionary *_userInfo;
}
- (instancetype)initWithDomain:(NSString *)domain code:(NSInteger)code userInfo:(NSDictionary *)userInfo;
- (NSInteger)code;
- (NSString *)domain;
- (NSDictionary *)userInfo;
- (NSString *)localizedDescription;
- (NSString *)localizedFailureReason;
- (NSString *)localizedRecoverySuggestion;
@end

@interface NSLocale : NSObject <NSCopying>
- (NSString *)localeIdentifier;
- (id)objectForKey:(id)key;
- (CFLocaleRef)_copied;
- (Boolean)_doesNotRequireSpecialCaseHandling;
- (void)_setDoesNotRequireSpecialCaseHandling;
- (CFDictionaryRef)_prefs;
- (CFStringRef)_copyDisplayNameForKey:(id)key value:(id)value;
@end

@interface NSTimeZone : NSObject <NSCopying>
- (NSString *)name;
- (NSData *)data;
- (NSString *)localizedName:(NSTimeZoneNameStyle)style locale:(NSLocale *)locale;
- (CFTimeInterval)_secondsFromGMTForAbsoluteTime:(CFAbsoluteTime)time;
- (CFStringRef)_copyAbbreviationForAbsoluteTime:(CFAbsoluteTime)time;
- (Boolean)_isDaylightSavingTimeForAbsoluteTime:(CFAbsoluteTime)time;
- (CFTimeInterval)_daylightSavingTimeOffsetForAbsoluteTime:(CFAbsoluteTime)time;
- (CFTimeInterval)_nextDaylightSavingTimeTransitionAfterAbsoluteTime:(CFAbsoluteTime)time;
@end

@interface NSURL : NSObject <NSCopying> {
    const struct __CFURL *_url;
}
- (instancetype)_initWithURL:(CFURLRef)url;
- (NSURL *)absoluteURL;
- (NSURL *)baseURL;
- (NSString *)relativeString;
- (NSString *)scheme;
- (NSString *)user;
- (NSString *)password;
- (NSString *)host;
- (NSNumber *)port;
- (NSString *)query;
- (NSString *)fragment;
- (BOOL)isFileReferenceURL;
- (CFURLRef)_cfurl;
@end

@interface NSTimer : NSObject
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)interval
                            target:(id)target
                          selector:(SEL)message
                          userInfo:(id)info
                           repeats:(BOOL)repeats;
- (instancetype)initWithFireDate:(NSDate *)date
                        interval:(NSTimeInterval)interval
                          target:(id)target
                        selector:(SEL)message
                        userInfo:(id)info
                         repeats:(BOOL)repeats;
- (instancetype)initWithFireDate:(NSDate *)date
                        interval:(NSTimeInterval)interval
                         repeats:(BOOL)repeats
                           block:(void (^)(NSTimer *timer))block;
- (void)fire;
- (NSDate *)fireDate;
- (void)setFireDate:(NSDate *)date;
- (id)userInfo;
- (BOOL)isValid;
- (void)invalidate;
- (NSTimeInterval)timeInterval;
- (NSTimeInterval)tolerance;
- (void)setTolerance:(NSTimeInterval)tolerance;
- (CFAbsoluteTime)_cffireTime;
@end

@interface NSMachPort : NSObject
- (BOOL)isValid;
- (void)invalidate;
- (uint32_t)machPort;
@end

@interface NSStream : NSObject
- (void)open;
- (void)close;
- (id)propertyForKey:(NSString *)key;
- (BOOL)setProperty:(id)property forKey:(NSString *)key;
- (NSUInteger)streamStatus;
- (NSError *)streamError;
- (CFStreamError)_cfStreamError;
@end

@interface NSInputStream : NSStream
- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)length;
- (BOOL)getBuffer:(uint8_t **)buffer length:(NSUInteger *)length;
- (BOOL)hasBytesAvailable;
@end

@interface NSOutputStream : NSStream
- (NSInteger)write:(const uint8_t *)buffer maxLength:(NSUInteger)length;
- (BOOL)hasSpaceAvailable;
@end

@interface NSMethodSignature : NSObject {
    struct signature *_signature;
}
+ (NSMethodSignature *)signatureWithObjCTypes:(const char *)types;
@end

@interface NSInvocation : NSObject {
    NSMethodSignature *_types;
    // The result and the arguments, where the signature says that each is.
    unsigned char *_values;
    id _heldResult;
    BOOL _holds;
}
@end

@interface NSObject (NSForwarding)
- (id)forwardingTargetForSelector:(SEL)message;
- (void)forwardInvocation:(NSInvocation *)invocation;
- (NSMethodSignature *)methodSignatureForSelector:(SEL)message;
@end

@interface NSNotification : NSObject <NSCopying>
+ (instancetype)notificationWithName:(NSString *)name object:(id)object userInfo:(NSDictionary *)info;
- (instancetype)initWithName:(NSString *)name object:(id)object userInfo:(NSDictionary *)info;
- (NSString *)name;
- (id)object;
- (NSDictionary *)userInfo;
@end

@interface NSNotificationCenter : NSObject {
    struct center *_center;
}
+ (NSNotificationCenter *)defaultCenter;
@end

@interface NSStream : NSObject
- (void)open;
- (void)close;
- (id)delegate;
- (void)setDelegate:(id)delegate;
- (id)propertyForKey:(NSString *)key;
- (BOOL)setProperty:(id)property forKey:(NSString *)key;
- (void)scheduleInRunLoop:(id)loop forMode:(NSString *)mode;
- (void)removeFromRunLoop:(id)loop forMode:(NSString *)mode;
- (NSUInteger)streamStatus;
- (NSError *)streamError;
@end

@interface NSInputStream : NSStream
- (NSInteger)read:(uint8_t *)buffer maxLength:(NSUInteger)length;
- (BOOL)getBuffer:(uint8_t **)buffer length:(NSUInteger *)length;
- (BOOL)hasBytesAvailable;
- (instancetype)initWithData:(NSData *)data;
- (instancetype)initWithURL:(NSURL *)url;
- (instancetype)initWithFileAtPath:(NSString *)path;
@end

@interface NSOutputStream : NSStream
- (NSInteger)write:(const uint8_t *)buffer maxLength:(NSUInteger)length;
- (BOOL)hasSpaceAvailable;
- (instancetype)initToMemory;
- (instancetype)initToBuffer:(uint8_t *)buffer capacity:(NSUInteger)capacity;
- (instancetype)initWithURL:(NSURL *)url append:(BOOL)appends;
- (instancetype)initToFileAtPath:(NSString *)path append:(BOOL)appends;
@end
