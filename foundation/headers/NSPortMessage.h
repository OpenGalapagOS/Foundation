// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSDate, NSPort;
NS_ASSUME_NONNULL_BEGIN

@interface NSPortMessage : NSObject
- (instancetype)initWithSendPort:(nullable NSPort *)to
                     receivePort:(nullable NSPort *)reply
                      components:(nullable NSArray *)components NS_DESIGNATED_INITIALIZER;
@property (nullable, readonly, copy) NSArray *components;
@property (nullable, readonly, retain) NSPort *receivePort;
@property (nullable, readonly, retain) NSPort *sendPort;
- (BOOL)sendBeforeDate:(NSDate *)date;
@property uint32_t msgid;
@end

NS_ASSUME_NONNULL_END
