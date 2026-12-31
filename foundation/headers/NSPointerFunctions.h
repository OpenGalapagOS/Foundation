// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(NSUInteger, NSPointerFunctionsOptions) {
    // Who keeps what is pointed to.
    NSPointerFunctionsStrongMemory = 0,
    NSPointerFunctionsZeroingWeakMemory = 1,
    NSPointerFunctionsOpaqueMemory = 2,
    NSPointerFunctionsMallocMemory = 3,
    NSPointerFunctionsMachVirtualMemory = 4,
    NSPointerFunctionsWeakMemory = 5,
    // What it is.
    NSPointerFunctionsObjectPersonality = 0,
    NSPointerFunctionsOpaquePersonality = 1 << 8,
    NSPointerFunctionsObjectPointerPersonality = 2 << 8,
    NSPointerFunctionsCStringPersonality = 3 << 8,
    NSPointerFunctionsStructPersonality = 4 << 8,
    NSPointerFunctionsIntegerPersonality = 5 << 8,
    // Whether a copy is taken instead.
    NSPointerFunctionsCopyIn = 1 << 16
};

@interface NSPointerFunctions : NSObject <NSCopying> {
  @private
    NSPointerFunctionsOptions _options;
}
- (instancetype)initWithOptions:(NSPointerFunctionsOptions)options NS_DESIGNATED_INITIALIZER;
+ (NSPointerFunctions *)pointerFunctionsWithOptions:(NSPointerFunctionsOptions)options;
@property (nullable) NSUInteger (*hashFunction)
    (const void *item, NSUInteger (*_Nullable size)(const void *item));
@property (nullable) BOOL (*isEqualFunction)
    (const void *item1, const void *item2, NSUInteger (*_Nullable size)(const void *item));
@property (nullable) NSUInteger (*sizeFunction)(const void *item);
@property (nullable) NSString *_Nullable (*descriptionFunction)(const void *item);
@property (nullable) void (*relinquishFunction)
    (const void *item, NSUInteger (*_Nullable size)(const void *item));
@property (nullable) void *_Nonnull (*acquireFunction)
    (const void *src, NSUInteger (*_Nullable size)(const void *item), BOOL shouldCopy);
@property BOOL usesStrongWriteBarrier;
@property BOOL usesWeakReadAndWriteBarriers;
@end

NS_ASSUME_NONNULL_END
