// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSDate.h>
#import <Foundation/NSNotification.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSMutableArray<ObjectType>, NSPort, NSPortMessage, NSRunLoop;
NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const NSPortDidBecomeInvalidNotification;

@protocol NSPortDelegate <NSObject>
@optional
- (void)handlePortMessage:(NSPortMessage *)message;
@end

@interface NSPort : NSObject <NSCopying>
+ (NSPort *)port;
- (void)invalidate;
@property (readonly, getter=isValid) BOOL valid;
- (void)setDelegate:(nullable id<NSPortDelegate>)delegate;
- (nullable id<NSPortDelegate>)delegate;
- (void)scheduleInRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode;
- (void)removeFromRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode;
@property (readonly) NSUInteger reservedSpaceLength;
- (BOOL)sendBeforeDate:(NSDate *)limit
            components:(nullable NSMutableArray *)components
                  from:(nullable NSPort *)reply
              reserved:(NSUInteger)reserved;
- (BOOL)sendBeforeDate:(NSDate *)limit
                 msgid:(NSUInteger)number
            components:(nullable NSMutableArray *)components
                  from:(nullable NSPort *)reply
              reserved:(NSUInteger)reserved;
@end

@protocol NSMachPortDelegate <NSPortDelegate>
@optional
- (void)handleMachMessage:(void *)message;
@end

typedef NS_OPTIONS(NSUInteger, NSMachPortOptions) {
    NSMachPortDeallocateNone = 0,
    NSMachPortDeallocateSendRight = 1UL << 0,
    NSMachPortDeallocateReceiveRight = 1UL << 1
};

@interface NSMachPort : NSPort
+ (NSPort *)portWithMachPort:(uint32_t)port;
+ (NSPort *)portWithMachPort:(uint32_t)port options:(NSMachPortOptions)options;
- (instancetype)initWithMachPort:(uint32_t)port;
- (instancetype)initWithMachPort:(uint32_t)port options:(NSMachPortOptions)options NS_DESIGNATED_INITIALIZER;
- (void)setDelegate:(nullable id<NSMachPortDelegate>)delegate;
- (nullable id<NSMachPortDelegate>)delegate;
@property (readonly) uint32_t machPort;
@end

NS_ASSUME_NONNULL_END
