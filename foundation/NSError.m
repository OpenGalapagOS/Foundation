// SPDX-License-Identifier: Apache-2.0
// The messages of errors that CoreFoundation does not send. CoreFoundation has the class.
#import "common.h"

NSErrorDomain const NSCocoaErrorDomain = @"NSCocoaErrorDomain";
NSErrorDomain const NSPOSIXErrorDomain = @"NSPOSIXErrorDomain";
NSErrorDomain const NSOSStatusErrorDomain = @"NSOSStatusErrorDomain";
NSErrorDomain const NSMachErrorDomain = @"NSMachErrorDomain";

NSErrorUserInfoKey const NSUnderlyingErrorKey = @"NSUnderlyingError";
NSErrorUserInfoKey const NSMultipleUnderlyingErrorsKey = @"NSMultipleUnderlyingErrorsKey";
NSErrorUserInfoKey const NSLocalizedDescriptionKey = @"NSLocalizedDescription";
NSErrorUserInfoKey const NSLocalizedFailureReasonErrorKey = @"NSLocalizedFailureReason";
NSErrorUserInfoKey const NSLocalizedRecoverySuggestionErrorKey = @"NSLocalizedRecoverySuggestion";
NSErrorUserInfoKey const NSLocalizedRecoveryOptionsErrorKey = @"NSLocalizedRecoveryOptions";
NSErrorUserInfoKey const NSRecoveryAttempterErrorKey = @"NSRecoveryAttempter";
NSErrorUserInfoKey const NSHelpAnchorErrorKey = @"NSHelpAnchor";
NSErrorUserInfoKey const NSDebugDescriptionErrorKey = @"NSDebugDescription";
NSErrorUserInfoKey const NSLocalizedFailureErrorKey = @"NSLocalizedFailure";
NSErrorUserInfoKey const NSStringEncodingErrorKey = @"NSStringEncoding";
NSErrorUserInfoKey const NSURLErrorKey = @"NSURL";
NSErrorUserInfoKey const NSFilePathErrorKey = @"NSFilePath";

// CoreFoundation keeps the blocks and asks them.
typedef id (^Provider)(NSError *, NSErrorUserInfoKey);
extern void CFErrorSetCallBackBlockForDomain(CFStringRef domain, Provider provider);
extern Provider CFErrorCopyCallBackBlockForDomain(CFStringRef domain);

@implementation NSError (NSExtendedError)
+ (instancetype)errorWithDomain:(NSErrorDomain)domain code:(NSInteger)code userInfo:(NSDictionary *)info {
    return [[[self alloc] initWithDomain:domain code:code userInfo:info] autorelease];
}

+ (Provider)userInfoValueProviderForDomain:(NSErrorDomain)domain {
    return [CFErrorCopyCallBackBlockForDomain((CFStringRef)domain) autorelease];
}
+ (void)setUserInfoValueProviderForDomain:(NSErrorDomain)domain provider:(Provider)provider {
    CHECK(domain, "there is no domain");
    CFErrorSetCallBackBlockForDomain((CFStringRef)domain, provider);
}

static id value(NSError *error, NSErrorUserInfoKey key) {
    id value = [[error userInfo] objectForKey:key];
    if (value) return value;
    Provider provider = [NSError userInfoValueProviderForDomain:[error domain]];
    return provider ? provider(error, key) : nil;
}
- (NSArray *)localizedRecoveryOptions {
    return value(self, NSLocalizedRecoveryOptionsErrorKey);
}
- (id)recoveryAttempter {
    return value(self, NSRecoveryAttempterErrorKey);
}
- (NSString *)helpAnchor {
    return value(self, NSHelpAnchorErrorKey);
}
- (NSArray *)underlyingErrors {
    NSMutableArray *errors = [NSMutableArray array];
    id one = [[self userInfo] objectForKey:NSUnderlyingErrorKey];
    if (one) [errors addObject:one];
    NSArray *more = [[self userInfo] objectForKey:NSMultipleUnderlyingErrorsKey];
    if (more) [errors addObjectsFromArray:more];
    return errors;
}
@end
