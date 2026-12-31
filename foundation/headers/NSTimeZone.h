// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSDate.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSData, NSDictionary<KeyType, ObjectType>, NSLocale, NSString;
NS_ASSUME_NONNULL_BEGIN

@interface NSTimeZone : NSObject <NSCopying, NSSecureCoding>
@property (readonly, copy) NSString *name;
@property (readonly, copy) NSData *data;
- (NSInteger)secondsFromGMTForDate:(NSDate *)date;
- (nullable NSString *)abbreviationForDate:(NSDate *)date;
- (BOOL)isDaylightSavingTimeForDate:(NSDate *)date;
- (NSTimeInterval)daylightSavingTimeOffsetForDate:(NSDate *)date;
- (nullable NSDate *)nextDaylightSavingTimeTransitionAfterDate:(NSDate *)date;
@end

typedef NS_ENUM(NSInteger, NSTimeZoneNameStyle) {
    NSTimeZoneNameStyleStandard,
    NSTimeZoneNameStyleShortStandard,
    NSTimeZoneNameStyleDaylightSaving,
    NSTimeZoneNameStyleShortDaylightSaving,
    NSTimeZoneNameStyleGeneric,
    NSTimeZoneNameStyleShortGeneric
};

@interface NSTimeZone (NSExtendedTimeZone)
@property (class, readonly, copy) NSTimeZone *systemTimeZone;
+ (void)resetSystemTimeZone;
@property (class, copy) NSTimeZone *defaultTimeZone;
@property (class, readonly, copy) NSTimeZone *localTimeZone;
@property (class, readonly, copy) NSArray<NSString *> *knownTimeZoneNames;
@property (class, copy) NSDictionary<NSString *, NSString *> *abbreviationDictionary;
@property (class, readonly, copy) NSString *timeZoneDataVersion;

@property (readonly) NSInteger secondsFromGMT;
@property (nullable, readonly, copy) NSString *abbreviation;
@property (readonly, getter=isDaylightSavingTime) BOOL daylightSavingTime;
@property (readonly) NSTimeInterval daylightSavingTimeOffset;
@property (nullable, readonly, copy) NSDate *nextDaylightSavingTimeTransition;
@property (readonly, copy) NSString *description;
- (BOOL)isEqualToTimeZone:(NSTimeZone *)zone;
- (nullable NSString *)localizedName:(NSTimeZoneNameStyle)style locale:(nullable NSLocale *)locale;
@end

@interface NSTimeZone (NSTimeZoneCreation)
+ (nullable instancetype)timeZoneWithName:(NSString *)name;
+ (nullable instancetype)timeZoneWithName:(NSString *)name data:(nullable NSData *)data;
- (nullable instancetype)initWithName:(NSString *)name;
- (nullable instancetype)initWithName:(NSString *)name data:(nullable NSData *)data;
+ (instancetype)timeZoneForSecondsFromGMT:(NSInteger)seconds;
+ (nullable instancetype)timeZoneWithAbbreviation:(NSString *)abbreviation;
@end

FOUNDATION_EXPORT NSNotificationName const NSSystemTimeZoneDidChangeNotification;

NS_ASSUME_NONNULL_END
