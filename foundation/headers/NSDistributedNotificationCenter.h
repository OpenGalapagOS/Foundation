// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSNotification.h>
@class NSDictionary, NSString;
NS_ASSUME_NONNULL_BEGIN

typedef NSString *NSDistributedNotificationCenterType NS_TYPED_EXTENSIBLE_ENUM;
FOUNDATION_EXPORT NSDistributedNotificationCenterType const NSLocalNotificationCenterType;

// What becomes of a notification while the center is suspended.
typedef NS_ENUM(NSUInteger, NSNotificationSuspensionBehavior) {
    NSNotificationSuspensionBehaviorDrop = 1,
    NSNotificationSuspensionBehaviorCoalesce = 2,
    NSNotificationSuspensionBehaviorHold = 3,
    NSNotificationSuspensionBehaviorDeliverImmediately = 4
};
typedef NS_OPTIONS(NSUInteger, NSDistributedNotificationOptions) {
    NSDistributedNotificationDeliverImmediately = 1UL << 0,
    NSDistributedNotificationPostToAllSessions = 1UL << 1
};
static const NSDistributedNotificationOptions NSNotificationDeliverImmediately =
    NSDistributedNotificationDeliverImmediately;
static const NSDistributedNotificationOptions NSNotificationPostToAllSessions =
    NSDistributedNotificationPostToAllSessions;

// Notifications to and from other programs. An object is a string, and the info is a property list.
@interface NSDistributedNotificationCenter : NSNotificationCenter
+ (NSDistributedNotificationCenter *)notificationCenterForType:(NSDistributedNotificationCenterType)type;
+ (NSDistributedNotificationCenter *)defaultCenter;
@property BOOL suspended;
- (void)addObserver:(id)observer
              selector:(SEL)message
                  name:(nullable NSNotificationName)name
                object:(nullable NSString *)object
    suspensionBehavior:(NSNotificationSuspensionBehavior)behavior;
- (void)addObserver:(id)observer
           selector:(SEL)message
               name:(nullable NSNotificationName)name
             object:(nullable NSString *)object;
- (void)removeObserver:(id)observer name:(nullable NSNotificationName)name object:(nullable NSString *)object;
- (void)postNotificationName:(NSNotificationName)name object:(nullable NSString *)object;
- (void)postNotificationName:(NSNotificationName)name
                      object:(nullable NSString *)object
                    userInfo:(nullable NSDictionary *)info;
- (void)postNotificationName:(NSNotificationName)name
                      object:(nullable NSString *)object
                    userInfo:(nullable NSDictionary *)info
          deliverImmediately:(BOOL)immediately;
- (void)postNotificationName:(NSNotificationName)name
                      object:(nullable NSString *)object
                    userInfo:(nullable NSDictionary *)info
                     options:(NSDistributedNotificationOptions)options;
@end

NS_ASSUME_NONNULL_END
