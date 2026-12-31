// SPDX-License-Identifier: Apache-2.0
#import <CoreFoundation/CFUUID.h>
#import <Foundation/NSObject.h>
#import <uuid/uuid.h>
NS_ASSUME_NONNULL_BEGIN

@interface NSUUID : NSObject <NSCopying, NSSecureCoding> {
  @private
    uuid_t _bytes;
}
+ (instancetype)UUID;
- (instancetype)init NS_DESIGNATED_INITIALIZER;
- (nullable instancetype)initWithUUIDString:(NSString *)string;
- (instancetype)initWithUUIDBytes:(const uuid_t _Nullable)bytes;
- (void)getUUIDBytes:(uuid_t _Nonnull)bytes;
- (NSComparisonResult)compare:(NSUUID *)other;
@property (readonly, copy) NSString *UUIDString;
@end

NS_ASSUME_NONNULL_END
