// SPDX-License-Identifier: Apache-2.0
// URLs. An object of a program's own class has a URL of CoreFoundation in it.
#include "classes.h"

@implementation NSURL
- (instancetype)_initWithURL:(CFURLRef)url {
    if ((self = [super init])) _url = url;
    if (url) return self;
    [self release];
    return nil;
}
- (void)dealloc {
    if (_url) CFRelease(_url);
    [super dealloc];
}
- (CFURLRef)_cfurl {
    return _url;
}
- (CFTypeID)_cfTypeID {
    return CFURLGetTypeID();
}
- (NSUInteger)hash {
    return CFHash([self _cfurl]);
}
- (BOOL)isEqual:(id)object {
    return object == self || (is(object, CFURLGetTypeID()) && CFEqual([self _cfurl], [object _cfurl]));
}
- (id)copyWithZone:(struct _NSZone *)zone {
    return [self retain];
}
- (NSString *)description {
    NSURL *base = [self baseURL];
    if (!base) return [self relativeString];
    CFStringRef format = CFSTR("%@ -- %@");
    return [(id)CFStringCreateWithFormat(NULL, NULL, format, [self relativeString], [base absoluteURL]) autorelease];
}

- (NSString *)relativeString {
    return (NSString *)CFURLGetString([self _cfurl]);
}
- (NSURL *)baseURL {
    return (NSURL *)CFURLGetBaseURL([self _cfurl]);
}
- (NSURL *)absoluteURL {
    return [(id)CFURLCopyAbsoluteURL([self _cfurl]) autorelease];
}
- (NSString *)scheme {
    return [(id)CFURLCopyScheme([self _cfurl]) autorelease];
}
// Of a URL that is relative to another the parts are those of both together.
#define OF_BOTH(name, function, ...) \
    CFURLRef whole = CFURLCopyAbsoluteURL([self _cfurl]); \
    CFStringRef name = function(whole, ##__VA_ARGS__); \
    CFRelease(whole); \
    return [(id)name autorelease]
- (NSString *)user {
    OF_BOTH(user, CFURLCopyUserName);
}
- (NSString *)password {
    OF_BOTH(password, CFURLCopyPassword);
}
- (NSString *)host {
    OF_BOTH(host, CFURLCopyHostName);
}
- (NSNumber *)port {
    CFURLRef whole = CFURLCopyAbsoluteURL([self _cfurl]);
    SInt32 port = CFURLGetPortNumber(whole);
    CFRelease(whole);
    return port < 0 ? nil : [(id)CFNumberCreate(NULL, kCFNumberSInt32Type, &port) autorelease];
}
- (NSString *)query {
    OF_BOTH(query, CFURLCopyQueryString, NULL);
}
- (NSString *)fragment {
    OF_BOTH(fragment, CFURLCopyFragment, NULL);
}
- (BOOL)isFileReferenceURL {
    return NO;
}
@end

@interface __NSCFURL : NSURL
@end
@implementation __NSCFURL
COUNTED_BY_COREFOUNDATION
KNOWN_BY_COREFOUNDATION
COMPARED_BY_COREFOUNDATION
DESCRIBED_BY_COREFOUNDATION
// A program that asks finds the class that it made.
- (Class)class {
    return [NSURL class];
}
- (CFURLRef)_cfurl {
    return (CFURLRef)self;
}
- (BOOL)isFileReferenceURL {
    return CFURLIsFileReferenceURL((CFURLRef)self);
}
@end
