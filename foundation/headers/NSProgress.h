// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
@class NSDictionary<KeyType, ObjectType>, NSNumber, NSString, NSURL;
NS_ASSUME_NONNULL_BEGIN

typedef NSString *NSProgressKind NS_TYPED_EXTENSIBLE_ENUM;
typedef NSString *NSProgressUserInfoKey NS_TYPED_EXTENSIBLE_ENUM;
typedef NSString *NSProgressFileOperationKind NS_TYPED_EXTENSIBLE_ENUM;

// How far some work is, with the work of others as parts of it. Other programs are not told of it.
@interface NSProgress : NSObject
+ (nullable NSProgress *)currentProgress;
+ (NSProgress *)progressWithTotalUnitCount:(int64_t)count;
+ (NSProgress *)discreteProgressWithTotalUnitCount:(int64_t)count;
+ (NSProgress *)progressWithTotalUnitCount:(int64_t)count parent:(NSProgress *)parent pendingUnitCount:(int64_t)share;
- (instancetype)initWithParent:(nullable NSProgress *)parent
                      userInfo:(nullable NSDictionary<NSProgressUserInfoKey, id> *)info NS_DESIGNATED_INITIALIZER;
- (void)becomeCurrentWithPendingUnitCount:(int64_t)share;
- (void)performAsCurrentWithPendingUnitCount:(int64_t)share
                                  usingBlock:(void (^NS_NOESCAPE)(void))work NS_REFINED_FOR_SWIFT;
- (void)resignCurrent;
- (void)addChild:(NSProgress *)child withPendingUnitCount:(int64_t)share;

@property int64_t totalUnitCount;
@property int64_t completedUnitCount;
@property(null_resettable, copy) NSString *localizedDescription;
@property(null_resettable, copy) NSString *localizedAdditionalDescription;
@property(getter=isCancellable) BOOL cancellable;
@property(getter=isPausable) BOOL pausable;
@property(readonly, getter=isCancelled) BOOL cancelled;
@property(readonly, getter=isPaused) BOOL paused;
@property(nullable, copy) void (^cancellationHandler)(void);
@property(nullable, copy) void (^pausingHandler)(void);
@property(nullable, copy) void (^resumingHandler)(void);
@property(readonly, getter=isIndeterminate) BOOL indeterminate;
@property(readonly) double fractionCompleted;
@property(readonly, getter=isFinished) BOOL finished;
- (void)cancel;
- (void)pause;
- (void)resume;

- (void)setUserInfoObject:(nullable id)object forKey:(NSProgressUserInfoKey)key;
@property(readonly, copy) NSDictionary<NSProgressUserInfoKey, id> *userInfo;
@property(nullable, copy) NSProgressKind kind;
@property(nullable, copy) NSNumber *estimatedTimeRemaining NS_REFINED_FOR_SWIFT;
@property(nullable, copy) NSNumber *throughput NS_REFINED_FOR_SWIFT;
@property(nullable, copy) NSProgressFileOperationKind fileOperationKind;
@property(nullable, copy) NSURL *fileURL;
@property(nullable, copy) NSNumber *fileTotalCount NS_REFINED_FOR_SWIFT;
@property(nullable, copy) NSNumber *fileCompletedCount NS_REFINED_FOR_SWIFT;
@end

@protocol NSProgressReporting <NSObject>
@property(readonly) NSProgress *progress;
@end

FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressEstimatedTimeRemainingKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressThroughputKey;
FOUNDATION_EXPORT NSProgressKind const NSProgressKindFile;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileOperationKindKey;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindDownloading;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindDecompressingAfterDownloading;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindReceiving;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindCopying;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindUploading;
FOUNDATION_EXPORT NSProgressFileOperationKind const NSProgressFileOperationKindDuplicating;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileURLKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileTotalCountKey;
FOUNDATION_EXPORT NSProgressUserInfoKey const NSProgressFileCompletedCountKey;

NS_ASSUME_NONNULL_END
