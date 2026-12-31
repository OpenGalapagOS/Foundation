// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
@class NSString;
NS_ASSUME_NONNULL_BEGIN

@interface NSPersonNameComponents : NSObject <NSCopying, NSSecureCoding> {
  @private
    NSString *_namePrefix, *_givenName, *_middleName, *_familyName, *_nameSuffix, *_nickname;
    NSPersonNameComponents *_phoneticRepresentation;
}
@property (nullable, copy) NSString *namePrefix;
@property (nullable, copy) NSString *givenName;
@property (nullable, copy) NSString *middleName;
@property (nullable, copy) NSString *familyName;
@property (nullable, copy) NSString *nameSuffix;
@property (nullable, copy) NSString *nickname;
@property (nullable, copy) NSPersonNameComponents *phoneticRepresentation;
@end

NS_ASSUME_NONNULL_END
