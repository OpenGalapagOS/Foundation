// SPDX-License-Identifier: Apache-2.0
// Errors: those that are made as NSError, and CoreFoundation's own.
#include "classes.h"

// It takes either kind.
extern CFStringRef _CFErrorCreateDebugDescription(CFErrorRef error);

@implementation NSError
- (instancetype)initWithDomain:(NSString *)domain code:(NSInteger)code userInfo:(NSDictionary *)userInfo {
    CHECK(domain, "an error has a domain");
    if ((self = [super init])) {
        _domain = [domain copyWithZone:NULL];
        _code = code;
        _userInfo = [userInfo copyWithZone:NULL];
    }
    return self;
}
- (void)dealloc {
    [_domain release];
    [_userInfo release];
    [super dealloc];
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
- (NSInteger)code {
    return _code;
}
- (NSString *)domain {
    return _domain;
}
- (NSDictionary *)userInfo {
    return _userInfo ? _userInfo : [NSDictionary dictionaryWithObjects:NULL forKeys:NULL count:0];
}

// CoreFoundation has the words. It gets an error of its own with the same in it.
static CFErrorRef copied(NSError *error) {
    return CFErrorCreate(NULL, (CFStringRef)[error domain], [error code], (CFDictionaryRef)[error userInfo]);
}
- (NSString *)localizedDescription {
    CFErrorRef copy = copied(self);
    CFStringRef text = CFErrorCopyDescription(copy);
    CFRelease(copy);
    return [(id)text autorelease];
}
- (NSString *)localizedFailureReason {
    CFErrorRef copy = copied(self);
    CFStringRef text = CFErrorCopyFailureReason(copy);
    CFRelease(copy);
    return [(id)text autorelease];
}
- (NSString *)localizedRecoverySuggestion {
    CFErrorRef copy = copied(self);
    CFStringRef text = CFErrorCopyRecoverySuggestion(copy);
    CFRelease(copy);
    return [(id)text autorelease];
}

- (CFTypeID)_cfTypeID {
    return CFErrorGetTypeID();
}
- (NSUInteger)hash {
    return [[self domain] hash] + (NSUInteger)[self code];
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFErrorGetTypeID()) && [self code] == [object code] &&
                              [[self domain] isEqual:[object domain]] && [[self userInfo] isEqual:[object userInfo]]);
}
- (NSString *)description {
    return [(id)_CFErrorCreateDebugDescription((CFErrorRef)self) autorelease];
}
@end

@interface __NSCFError : NSError
@end
#define ERROR ((CFErrorRef)self)
@implementation __NSCFError
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
- (NSString *)description {
    return [(id)CFCopyDescription(ERROR) autorelease];
}
- (NSInteger)code {
    return CFErrorGetCode(ERROR);
}
- (NSString *)domain {
    return (NSString *)CFErrorGetDomain(ERROR);
}
- (NSDictionary *)userInfo {
    return [(id)CFErrorCopyUserInfo(ERROR) autorelease];
}
- (NSString *)localizedDescription {
    return [(id)CFErrorCopyDescription(ERROR) autorelease];
}
- (NSString *)localizedFailureReason {
    return [(id)CFErrorCopyFailureReason(ERROR) autorelease];
}
- (NSString *)localizedRecoverySuggestion {
    return [(id)CFErrorCopyRecoverySuggestion(ERROR) autorelease];
}
@end
