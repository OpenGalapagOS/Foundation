// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
@class NSInvocation, NSMethodSignature, NSString;
NS_ASSUME_NONNULL_BEGIN

NS_ROOT_CLASS
@interface NSProxy <NSObject> {
    Class isa;
}
+ (id)alloc;
+ (id)allocWithZone:(nullable NSZone *)zone NS_AUTOMATED_REFCOUNT_UNAVAILABLE;
+ (Class)class;
- (void)forwardInvocation:(NSInvocation *)invocation;
- (nullable NSMethodSignature *)methodSignatureForSelector:(SEL)message NS_SWIFT_UNAVAILABLE("There are closures");
- (void)dealloc;
@property (readonly, copy) NSString *description;
@property (readonly, copy) NSString *debugDescription;
+ (BOOL)respondsToSelector:(SEL)message;
- (BOOL)allowsWeakReference;
- (BOOL)retainWeakReference;
@end

NS_ASSUME_NONNULL_END
