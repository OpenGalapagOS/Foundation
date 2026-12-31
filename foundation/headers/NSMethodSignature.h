// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UNAVAILABLE("There are closures")
@interface NSMethodSignature : NSObject {
  @private
    void *_signature;
}
+ (nullable NSMethodSignature *)signatureWithObjCTypes:(const char *)types;
@property (readonly) NSUInteger numberOfArguments;
- (const char *)getArgumentTypeAtIndex:(NSUInteger)index NS_RETURNS_INNER_POINTER;
@property (readonly) NSUInteger frameLength;
- (BOOL)isOneway;
@property (readonly) const char *methodReturnType NS_RETURNS_INNER_POINTER;
@property (readonly) NSUInteger methodReturnLength;
@end

NS_ASSUME_NONNULL_END
