// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSNotification.h>
#import <Foundation/NSObject.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSDate.h>
@class NSArray<ObjectType>, NSMutableDictionary<KeyType, ObjectType>, NSNumber, NSString;
NS_ASSUME_NONNULL_BEGIN

@interface NSThread : NSObject
@property (class, readonly, strong) NSThread *currentThread;
@property (class, readonly, strong) NSThread *mainThread;
@property (class, readonly) BOOL isMainThread;
+ (BOOL)isMultiThreaded;
+ (void)detachNewThreadWithBlock:(void (^)(void))block;
+ (void)detachNewThreadSelector:(SEL)message toTarget:(id)target withObject:(nullable id)argument;
+ (void)sleepUntilDate:(NSDate *)date;
+ (void)sleepForTimeInterval:(NSTimeInterval)interval;
+ (void)exit;
+ (double)threadPriority;
+ (BOOL)setThreadPriority:(double)priority;
@property (class, readonly, copy) NSArray<NSNumber *> *callStackReturnAddresses;
@property (class, readonly, copy) NSArray<NSString *> *callStackSymbols;
- (instancetype)init NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithTarget:(id)target selector:(SEL)message object:(nullable id)argument;
- (instancetype)initWithBlock:(void (^)(void))block;
@property (readonly, retain) NSMutableDictionary *threadDictionary;
@property double threadPriority;
@property NSQualityOfService qualityOfService;
@property (nullable, copy) NSString *name;
@property NSUInteger stackSize;
@property (readonly) BOOL isMainThread;
@property (readonly, getter=isExecuting) BOOL executing;
@property (readonly, getter=isFinished) BOOL finished;
@property (readonly, getter=isCancelled) BOOL cancelled;
- (void)cancel;
- (void)start;
- (void)main;
@end

FOUNDATION_EXPORT NSNotificationName const NSWillBecomeMultiThreadedNotification;
FOUNDATION_EXPORT NSNotificationName const NSDidBecomeSingleThreadedNotification;
FOUNDATION_EXPORT NSNotificationName const NSThreadWillExitNotification;

@interface NSObject (NSThreadPerformAdditions)
- (void)performSelectorOnMainThread:(SEL)message
                         withObject:(nullable id)argument
                      waitUntilDone:(BOOL)wait
                              modes:(nullable NSArray<NSString *> *)modes;
- (void)performSelectorOnMainThread:(SEL)message withObject:(nullable id)argument waitUntilDone:(BOOL)wait;
- (void)performSelector:(SEL)message
               onThread:(NSThread *)thread
             withObject:(nullable id)argument
          waitUntilDone:(BOOL)wait
                  modes:(nullable NSArray<NSString *> *)modes;
- (void)performSelector:(SEL)message
               onThread:(NSThread *)thread
             withObject:(nullable id)argument
          waitUntilDone:(BOOL)wait;
- (void)performSelectorInBackground:(SEL)message withObject:(nullable id)argument;
@end

NS_ASSUME_NONNULL_END
