// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
#import <Foundation/NSDate.h>
#import <Foundation/NSRange.h>
@class NSArray<ObjectType>, NSDictionary<KeyType, ObjectType>, NSRegularExpression, NSString, NSTimeZone, NSURL;
NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(uint64_t, NSTextCheckingType) {
    NSTextCheckingTypeOrthography = 1ULL << 0,
    NSTextCheckingTypeSpelling = 1ULL << 1,
    NSTextCheckingTypeGrammar = 1ULL << 2,
    NSTextCheckingTypeDate = 1ULL << 3,
    NSTextCheckingTypeAddress = 1ULL << 4,
    NSTextCheckingTypeLink = 1ULL << 5,
    NSTextCheckingTypeQuote = 1ULL << 6,
    NSTextCheckingTypeDash = 1ULL << 7,
    NSTextCheckingTypeReplacement = 1ULL << 8,
    NSTextCheckingTypeCorrection = 1ULL << 9,
    NSTextCheckingTypeRegularExpression = 1ULL << 10,
    NSTextCheckingTypePhoneNumber = 1ULL << 11,
    NSTextCheckingTypeTransitInformation = 1ULL << 12
};
typedef uint64_t NSTextCheckingTypes;
NS_ENUM(NSTextCheckingTypes){NSTextCheckingAllSystemTypes = 0xffffffffULL,
                             NSTextCheckingAllCustomTypes = 0xffffffffULL << 32,
                             NSTextCheckingAllTypes = (NSTextCheckingAllSystemTypes | NSTextCheckingAllCustomTypes)};

@interface NSTextCheckingResult : NSObject <NSCopying, NSSecureCoding>
@property(readonly) NSTextCheckingType resultType;
@property(readonly) NSRange range;
@end

typedef NSString *NSTextCheckingKey NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingNameKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingJobTitleKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingOrganizationKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingStreetKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingCityKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingStateKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingZIPKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingCountryKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingPhoneKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingAirlineKey;
FOUNDATION_EXPORT NSTextCheckingKey const NSTextCheckingFlightKey;

@interface NSTextCheckingResult (NSTextCheckingResultOptional)
@property(nullable, readonly, copy) NSDate *date;
@property(nullable, readonly, copy) NSTimeZone *timeZone;
@property(readonly) NSTimeInterval duration;
@property(nullable, readonly, copy) NSURL *URL;
@property(nullable, readonly, copy) NSString *phoneNumber;
@property(nullable, readonly, copy) NSDictionary<NSTextCheckingKey, NSString *> *components;
@property(nullable, readonly, copy) NSDictionary<NSTextCheckingKey, NSString *> *addressComponents;
@property(nullable, readonly, copy) NSString *replacementString;
@property(nullable, readonly, copy) NSRegularExpression *regularExpression;
@property(readonly) NSUInteger numberOfRanges;
- (NSRange)rangeAtIndex:(NSUInteger)index;
- (NSRange)rangeWithName:(NSString *)name;
- (NSTextCheckingResult *)resultByAdjustingRangesWithOffset:(NSInteger)offset;
@end

@interface NSTextCheckingResult (NSTextCheckingResultCreation)
+ (NSTextCheckingResult *)regularExpressionCheckingResultWithRanges:(NSRangePointer)ranges
                                                              count:(NSUInteger)count
                                                  regularExpression:(NSRegularExpression *)expression;
+ (NSTextCheckingResult *)replacementCheckingResultWithRange:(NSRange)range replacementString:(NSString *)string;
+ (NSTextCheckingResult *)correctionCheckingResultWithRange:(NSRange)range replacementString:(NSString *)string;
+ (NSTextCheckingResult *)spellCheckingResultWithRange:(NSRange)range;
+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range date:(NSDate *)date;
+ (NSTextCheckingResult *)dateCheckingResultWithRange:(NSRange)range
                                                 date:(NSDate *)date
                                             timeZone:(NSTimeZone *)zone
                                             duration:(NSTimeInterval)duration;
+ (NSTextCheckingResult *)linkCheckingResultWithRange:(NSRange)range URL:(NSURL *)url;
+ (NSTextCheckingResult *)phoneNumberCheckingResultWithRange:(NSRange)range phoneNumber:(NSString *)number;
+ (NSTextCheckingResult *)addressCheckingResultWithRange:(NSRange)range
                                              components:(NSDictionary<NSTextCheckingKey, NSString *> *)components;
+ (NSTextCheckingResult *)transitInformationCheckingResultWithRange:(NSRange)range
                                                         components:
                                                             (NSDictionary<NSTextCheckingKey, NSString *> *)components;
@end

NS_ASSUME_NONNULL_END
