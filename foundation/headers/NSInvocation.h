// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
@class NSMethodSignature;
NS_ASSUME_NONNULL_BEGIN

NS_SWIFT_UNAVAILABLE("There are closures")
@interface NSInvocation : NSObject {
  @private
    NSMethodSignature *_types;
    unsigned char *_values;
    id _heldResult;
    BOOL _holds;
}
+ (NSInvocation *)invocationWithMethodSignature:(NSMethodSignature *)signature;
@property (readonly, retain) NSMethodSignature *methodSignature;
- (void)retainArguments;
@property (readonly) BOOL argumentsRetained;
@property (nullable, assign) id target;
@property SEL selector;
- (void)getReturnValue:(void *)value;
- (void)setReturnValue:(void *)value;
- (void)getArgument:(void *)value atIndex:(NSInteger)index;
- (void)setArgument:(void *)value atIndex:(NSInteger)index;
- (void)invoke;
- (void)invokeWithTarget:(id)target;
- (void)invokeUsingIMP:(IMP)function;
@end

NS_ASSUME_NONNULL_END
