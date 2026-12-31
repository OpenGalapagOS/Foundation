// SPDX-License-Identifier: Apache-2.0
// The messages of URLs that CoreFoundation does not send, and the parts of a URL. CoreFoundation has the class.
#import "coder.h"
#include <CoreFoundation/CFURLComponents.h>
#include <limits.h>
#include <sys/stat.h>

NSString *const NSURLFileScheme = @"file";

#define SELF ((CFURLRef)self)
#define GIVEN(object) [(id)(object) autorelease]

#pragma mark Characters

@implementation NSCharacterSet (NSURLUtilities)
#define ALLOWED(part) \
    +(NSCharacterSet *)URL##part##AllowedCharacterSet { \
        return (id)_CFURLComponentsGetURL##part##AllowedCharacterSet(); \
    }
ALLOWED(User)
ALLOWED(Password)
ALLOWED(Host)
ALLOWED(Path)
ALLOWED(Query)
ALLOWED(Fragment)
@end

@implementation NSString (NSURLUtilities)
- (NSString *)stringByAddingPercentEncodingWithAllowedCharacters:(NSCharacterSet *)allowed {
    return GIVEN(_CFStringCreateByAddingPercentEncodingWithAllowedCharacters(NULL, (CFStringRef)self,
                                                                             (CFCharacterSetRef)allowed));
}
- (NSString *)stringByRemovingPercentEncoding {
    return GIVEN(_CFStringCreateByRemovingPercentEncoding(NULL, (CFStringRef)self));
}
@end

// The same text with each character that a URL can not have there as the numbers of its bytes.
static NSString *encoded(NSString *string) {
    const char *text = [string UTF8String];
    if (!text) return nil;
    size_t length = strlen(text);
    char *room = malloc(3 * length + 1), *to = room;
    const char *host = strstr(text, "://");
    size_t host_from = host ? (size_t)(host - text) + 3 : length;
    size_t host_to = host_from + strcspn(text + host_from, "/?#");
    BOOL fragment = NO;
    for (size_t at = 0; at < length; at++) {
        unsigned char one = (unsigned char)text[at];
        BOOL keeps = one < 0x80 && (isalnum(one) || strchr("-._~:/?@!$&'()*+,;=", one));
        if (one == '%') keeps = isxdigit(text[at + 1]) && isxdigit(text[at + 2]);
        if (one == '[' || one == ']') keeps = at >= host_from && at < host_to;
        if (one == '#') {
            keeps = !fragment;
            fragment = YES;
        }
        if (keeps)
            *to++ = (char)one;
        else
            to += snprintf(to, 4, "%%%02X", one);
    }
    NSString *all = [[[NSString alloc] initWithBytes:room length:(NSUInteger)(to - room)
                                            encoding:NSUTF8StringEncoding] autorelease];
    free(room);
    return all;
}

#pragma mark Making

@implementation NSURL (NSURLCreation)
- (instancetype)initWithString:(NSString *)string {
    return [self initWithString:string relativeToURL:nil];
}
- (instancetype)initWithString:(NSString *)string encodingInvalidCharacters:(BOOL)encoding {
    CHECK(string, "there is no string");
    CFURLRef url = CFURLCreateWithString(NULL, (CFStringRef)string, NULL);
    if (!url && encoding) url = CFURLCreateWithString(NULL, (CFStringRef)encoded(string), NULL);
    return [self _initWithURL:url];
}
- (instancetype)initWithString:(NSString *)string relativeToURL:(NSURL *)base {
    CHECK(string, "there is no string");
    CFURLRef url = CFURLCreateWithString(NULL, (CFStringRef)string, (CFURLRef)base);
    if (!url) url = CFURLCreateWithString(NULL, (CFStringRef)encoded(string), (CFURLRef)base);
    return [self _initWithURL:url];
}
+ (instancetype)URLWithString:(NSString *)string {
    return GIVEN([[self alloc] initWithString:string]);
}
+ (instancetype)URLWithString:(NSString *)string encodingInvalidCharacters:(BOOL)encoding {
    return GIVEN([[self alloc] initWithString:string encodingInvalidCharacters:encoding]);
}
+ (instancetype)URLWithString:(NSString *)string relativeToURL:(NSURL *)base {
    return GIVEN([[self alloc] initWithString:string relativeToURL:base]);
}
- (instancetype)initWithScheme:(NSString *)scheme host:(NSString *)host path:(NSString *)path {
    NSURLComponents *parts = [[[NSURLComponents alloc] init] autorelease];
    parts.scheme = scheme;
    parts.host = host;
    parts.path = path;
    return [self _initWithURL:(CFURLRef)[[parts URL] retain]];
}

// Whether a folder is at a path. A path that ends with a slash says so itself.
static BOOL folder(NSString *path, NSURL *base) {
    if ([path hasSuffix:@"/"]) return YES;
    if (base && ![path hasPrefix:@"/"]) path = [[base path] stringByAppendingPathComponent:path];
    struct stat its;
    return [path length] && stat([path fileSystemRepresentation], &its) == 0 && S_ISDIR(its.st_mode);
}
- (instancetype)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)folder relativeToURL:(NSURL *)base {
    CHECK(path, "there is no path");
    if (![path length]) path = @".", folder = YES;
    return [self
        _initWithURL:base ? CFURLCreateWithFileSystemPathRelativeToBase(NULL, (CFStringRef)path, kCFURLPOSIXPathStyle,
                                                                        folder, (CFURLRef)base)
                          : CFURLCreateWithFileSystemPath(NULL, (CFStringRef)path, kCFURLPOSIXPathStyle, folder)];
}
- (instancetype)initFileURLWithPath:(NSString *)path relativeToURL:(NSURL *)base {
    CHECK(path, "there is no path");
    return [self initFileURLWithPath:path isDirectory:folder(path, base) relativeToURL:base];
}
- (instancetype)initFileURLWithPath:(NSString *)path isDirectory:(BOOL)folder {
    return [self initFileURLWithPath:path isDirectory:folder relativeToURL:nil];
}
- (instancetype)initFileURLWithPath:(NSString *)path {
    return [self initFileURLWithPath:path relativeToURL:nil];
}
- (instancetype)initFileURLWithFileSystemRepresentation:(const char *)path
                                            isDirectory:(BOOL)folder
                                          relativeToURL:(NSURL *)base {
    CHECK(path, "there is no path");
    CFIndex length = (CFIndex)strlen(path);
    return [self _initWithURL:CFURLCreateFromFileSystemRepresentationRelativeToBase(NULL, (const UInt8 *)path, length,
                                                                                    folder, (CFURLRef)base)];
}
+ (NSURL *)fileURLWithPath:(NSString *)path isDirectory:(BOOL)folder relativeToURL:(NSURL *)base {
    return GIVEN([[self alloc] initFileURLWithPath:path isDirectory:folder relativeToURL:base]);
}
+ (NSURL *)fileURLWithPath:(NSString *)path relativeToURL:(NSURL *)base {
    return GIVEN([[self alloc] initFileURLWithPath:path relativeToURL:base]);
}
+ (NSURL *)fileURLWithPath:(NSString *)path isDirectory:(BOOL)folder {
    return GIVEN([[self alloc] initFileURLWithPath:path isDirectory:folder]);
}
+ (NSURL *)fileURLWithPath:(NSString *)path {
    return GIVEN([[self alloc] initFileURLWithPath:path]);
}
+ (NSURL *)fileURLWithFileSystemRepresentation:(const char *)path isDirectory:(BOOL)folder relativeToURL:(NSURL *)base {
    return GIVEN([[self alloc] initFileURLWithFileSystemRepresentation:path isDirectory:folder relativeToURL:base]);
}

- (instancetype)initWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)base {
    CHECK(data, "there is no data");
    CFStringEncoding encoding = kCFStringEncodingUTF8;
    CFURLRef url = CFURLCreateWithBytes(NULL, [data bytes], (CFIndex)[data length], encoding, (CFURLRef)base);
    if (!url) {
        encoding = kCFStringEncodingISOLatin1;
        url = CFURLCreateWithBytes(NULL, [data bytes], (CFIndex)[data length], encoding, (CFURLRef)base);
    }
    return [self _initWithURL:url];
}
- (instancetype)initAbsoluteURLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)base {
    CHECK(data, "there is no data");
    CFIndex length = (CFIndex)[data length];
    CFURLRef its = (CFURLRef)base;
    CFURLRef url = CFURLCreateAbsoluteURLWithBytes(NULL, [data bytes], length, kCFStringEncodingUTF8, its, false);
    if (!url) url = CFURLCreateAbsoluteURLWithBytes(NULL, [data bytes], length, kCFStringEncodingISOLatin1, its, false);
    return [self _initWithURL:url];
}
+ (NSURL *)URLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)base {
    return GIVEN([[self alloc] initWithDataRepresentation:data relativeToURL:base]);
}
+ (NSURL *)absoluteURLWithDataRepresentation:(NSData *)data relativeToURL:(NSURL *)base {
    return GIVEN([[self alloc] initAbsoluteURLWithDataRepresentation:data relativeToURL:base]);
}

#pragma mark Parts

- (NSData *)dataRepresentation {
    return GIVEN(CFURLCreateData(NULL, SELF, kCFStringEncodingUTF8, false));
}
- (NSString *)absoluteString {
    return [[self absoluteURL] relativeString];
}
- (NSString *)resourceSpecifier {
    // All that is after the scheme, where the URL has one.
    if ([self baseURL]) return [self relativeString];
    NSString *string = [self relativeString], *scheme = [self scheme];
    return scheme ? [string substringFromIndex:[scheme length] + 1] : string;
}
static NSString *path(CFURLRef url) {
    NSString *path = GIVEN(CFURLCopyFileSystemPath(url, kCFURLPOSIXPathStyle));
    return path || !CFURLCanBeDecomposed(url) ? path : @"";
}
- (NSString *)path {
    return path((CFURLRef)[self absoluteURL]);
}
- (NSString *)relativePath {
    return path(SELF);
}
- (BOOL)hasDirectoryPath {
    return CFURLHasDirectoryPath(SELF);
}
- (BOOL)isFileURL {
    return [[self scheme] caseInsensitiveCompare:NSURLFileScheme] == NSOrderedSame && [self scheme];
}
- (BOOL)getFileSystemRepresentation:(char *)buffer maxLength:(NSUInteger)size {
    return CFURLGetFileSystemRepresentation(SELF, true, (UInt8 *)buffer, (CFIndex)size);
}
- (const char *)fileSystemRepresentation {
    NSMutableData *room = [NSMutableData dataWithLength:PATH_MAX];
    if (![self getFileSystemRepresentation:[room mutableBytes] maxLength:PATH_MAX])
        _CFObjectThrow(NSInvalidArgumentException, self, _cmd, "it can not be a path");
    return [room bytes];
}
- (NSURL *)standardizedURL {
    NSURLComponents *parts = [NSURLComponents componentsWithURL:self resolvingAgainstBaseURL:NO];
    NSString *path = [parts percentEncodedPath];
    if (!path) return self;
    NSMutableArray *names = [NSMutableArray array];
    BOOL absolute = [path hasPrefix:@"/"], ends = [path hasSuffix:@"/"];
    for (NSString *name in [path componentsSeparatedByString:@"/"]) {
        BOOL up = [name isEqualToString:@".."];
        if (up && [names count] && ![[names lastObject] isEqualToString:@".."])
            [names removeLastObject];
        else if ([name length] && ![name isEqualToString:@"."] && !(up && absolute))
            [names addObject:name];
        ends |= up || [name isEqualToString:@"."];
        if ([name length] && !up && ![name isEqualToString:@"."]) ends = [path hasSuffix:@"/"];
    }
    path = [names componentsJoinedByString:@"/"];
    if (absolute) path = [@"/" stringByAppendingString:path];
    if (ends && [names count]) path = [path stringByAppendingString:@"/"];
    [parts setPercentEncodedPath:path];
    return [parts URLRelativeToURL:[self baseURL]];
}
@end

@implementation NSURL (NSURLPathUtilities)
+ (NSURL *)fileURLWithPathComponents:(NSArray *)components {
    return [self fileURLWithPath:[NSString pathWithComponents:components]
                     isDirectory:[[components lastObject] hasSuffix:@"/"]];
}
- (NSArray *)pathComponents {
    return [[self path] pathComponents];
}
- (NSString *)lastPathComponent {
    return [[self path] lastPathComponent];
}
- (NSString *)pathExtension {
    return [[self path] pathExtension];
}
- (NSURL *)URLByAppendingPathComponent:(NSString *)component isDirectory:(BOOL)folder {
    return GIVEN(CFURLCreateCopyAppendingPathComponent(NULL, SELF, (CFStringRef)component, folder));
}
- (NSURL *)URLByAppendingPathComponent:(NSString *)component {
    BOOL is = [self isFileURL] ? folder(component, self) : [component hasSuffix:@"/"];
    return [self URLByAppendingPathComponent:component isDirectory:is];
}
- (NSURL *)URLByDeletingLastPathComponent {
    return GIVEN(CFURLCreateCopyDeletingLastPathComponent(NULL, SELF));
}
- (NSURL *)URLByAppendingPathExtension:(NSString *)extension {
    return GIVEN(CFURLCreateCopyAppendingPathExtension(NULL, SELF, (CFStringRef)extension));
}
- (NSURL *)URLByDeletingPathExtension {
    return GIVEN(CFURLCreateCopyDeletingPathExtension(NULL, SELF));
}
- (NSURL *)URLByStandardizingPath {
    return [self isFileURL] ? [NSURL fileURLWithPath:[[self path] stringByStandardizingPath]] : [self standardizedURL];
}
- (NSURL *)URLByResolvingSymlinksInPath {
    return [self isFileURL] ? [NSURL fileURLWithPath:[[self path] stringByResolvingSymlinksInPath]] : self;
}
@end

@interface __NSPlaceholderURL : NSURL {
  @public
    BOOL changing;
}
@end
@implementation __NSPlaceholderURL
PLACEHOLDER
- (instancetype)_initWithURL:(CFURLRef)url {
    return (id)url;
}
@end
@implementation NSURL (NSPlaceholder)
PLACEHOLDERS(NSURL, NSURL, __NSPlaceholderURL)
@end

#pragma mark The parts of a URL, each on its own

@implementation NSURLQueryItem
- (instancetype)init {
    return [self initWithName:@"" value:nil];
}
- (instancetype)initWithName:(NSString *)name value:(NSString *)value {
    CHECK(name, "an item has a name");
    if ((self = [super init])) {
        _name = [name copy];
        _value = [value copy];
    }
    return self;
}
+ (instancetype)queryItemWithName:(NSString *)name value:(NSString *)value {
    return GIVEN([[self alloc] initWithName:name value:value]);
}
- (void)dealloc {
    [_name release];
    [_value release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [self retain];
}
- (NSString *)name {
    return _name;
}
- (NSString *)value {
    return _value;
}
- (NSUInteger)hash {
    return [_name hash] ^ [_value hash];
}
- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:[NSURLQueryItem class]] || ![_name isEqual:[object name]]) return NO;
    return _value == [object value] || [_value isEqual:[object value]];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %p> {name = %@, value = %@}", [self class], self, _name, _value];
}

+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [coder encodeObject:_name forKey:@"NS.name"];
    [coder encodeObject:_value forKey:@"NS.value"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    NSString *name = [coder decodeObjectOfClass:[NSString class] forKey:@"NS.name"];
    if (name) return [self initWithName:name value:[coder decodeObjectOfClass:[NSString class] forKey:@"NS.value"]];
    [self release];
    return nil;
}
@end

@implementation NSURLComponents
- (instancetype)_initWithParts:(CFURLComponentsRef)parts {
    if ((self = [super init])) _parts = parts;
    if (parts) return self;
    [self release];
    return nil;
}
- (instancetype)init {
    return [self _initWithParts:_CFURLComponentsCreate(NULL)];
}
- (instancetype)initWithURL:(NSURL *)url resolvingAgainstBaseURL:(BOOL)resolve {
    CHECK(url, "there is no URL");
    return [self _initWithParts:_CFURLComponentsCreateWithURL(NULL, (CFURLRef)url, resolve)];
}
- (instancetype)initWithString:(NSString *)string {
    return [self initWithString:string encodingInvalidCharacters:YES];
}
- (instancetype)initWithString:(NSString *)string encodingInvalidCharacters:(BOOL)encoding {
    CHECK(string, "there is no string");
    CFURLComponentsRef parts = _CFURLComponentsCreateWithString(NULL, (CFStringRef)string);
    if (!parts && encoding) parts = _CFURLComponentsCreateWithString(NULL, (CFStringRef)encoded(string));
    return [self _initWithParts:parts];
}
+ (instancetype)componentsWithURL:(NSURL *)url resolvingAgainstBaseURL:(BOOL)resolve {
    return GIVEN([[self alloc] initWithURL:url resolvingAgainstBaseURL:resolve]);
}
+ (instancetype)componentsWithString:(NSString *)string {
    return GIVEN([[self alloc] initWithString:string]);
}
+ (instancetype)componentsWithString:(NSString *)string encodingInvalidCharacters:(BOOL)encoding {
    return GIVEN([[self alloc] initWithString:string encodingInvalidCharacters:encoding]);
}
- (void)dealloc {
    if (_parts) CFRelease(_parts);
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] alloc] _initWithParts:_CFURLComponentsCreateCopy(NULL, _parts)];
}
- (NSUInteger)hash {
    return CFHash(_parts);
}
- (CFURLComponentsRef)_parts {
    return _parts;
}
- (BOOL)isEqual:(id)object {
    return object == self || ([object isKindOfClass:[NSURLComponents class]] && CFEqual(_parts, [object _parts]));
}

- (NSURL *)URL {
    return GIVEN(_CFURLComponentsCopyURL(_parts));
}
- (NSURL *)URLRelativeToURL:(NSURL *)base {
    return GIVEN(_CFURLComponentsCopyURLRelativeToURL(_parts, (CFURLRef)base));
}
- (NSString *)string {
    return GIVEN(_CFURLComponentsCopyString(_parts));
}
- (NSString *)description {
    return
        [NSString stringWithFormat:@"<%@ %p> {scheme = %@, user = %@, password = %@, host = %@, port = %@, path = %@, "
                                   @"query = %@, fragment = %@}",
                                   [self class], self, [self scheme], [self user], [self password], [self host],
                                   [self port], [self path], [self query], [self fragment]];
}

#define PART(name, Name) \
    -(NSString *)name { \
        return GIVEN(_CFURLComponentsCopy##Name(_parts)); \
    } \
    -(void)set##Name : (NSString *)value { \
        CHECK(_CFURLComponentsSet##Name(_parts, (CFStringRef)value), "it can not have this " #name); \
    }
PART(scheme, Scheme)
PART(user, User)
PART(password, Password)
PART(host, Host)
PART(path, Path)
PART(query, Query)
PART(fragment, Fragment)
PART(percentEncodedUser, PercentEncodedUser)
PART(percentEncodedPassword, PercentEncodedPassword)
PART(percentEncodedHost, PercentEncodedHost)
PART(percentEncodedPath, PercentEncodedPath)
PART(percentEncodedQuery, PercentEncodedQuery)
PART(percentEncodedFragment, PercentEncodedFragment)
- (NSString *)encodedHost {
    return [self percentEncodedHost];
}
- (void)setEncodedHost:(NSString *)host {
    [self setPercentEncodedHost:host];
}
- (NSNumber *)port {
    return GIVEN(_CFURLComponentsCopyPort(_parts));
}
- (void)setPort:(NSNumber *)port {
    CHECK(_CFURLComponentsSetPort(_parts, (CFNumberRef)port), "it can not have this port");
}
#define RANGE(Name) \
    -(NSRange)rangeOf##Name { \
        CFRange range = _CFURLComponentsGetRangeOf##Name(_parts); \
        return range.location == kCFNotFound ? NSMakeRange(NSNotFound, 0) \
                                             : NSMakeRange((NSUInteger)range.location, (NSUInteger)range.length); \
    }
RANGE(Scheme)
RANGE(User)
RANGE(Password)
RANGE(Host)
RANGE(Path)
RANGE(Query)
RANGE(Fragment)
RANGE(Port)

static NSArray *items(CFArrayRef pairs) {
    if (!pairs) return nil;
    NSMutableArray *items = [NSMutableArray array];
    for (NSDictionary *pair in (NSArray *)pairs) {
        NSString *value = [pair objectForKey:(id)_kCFURLComponentsValueKey];
        [items addObject:[NSURLQueryItem queryItemWithName:[pair objectForKey:(id)_kCFURLComponentsNameKey]
                                                     value:(id)value == (id)kCFNull ? nil : value]];
    }
    CFRelease(pairs);
    return items;
}
static NSArray *names(NSArray *items) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSURLQueryItem *item in items) [names addObject:[item name]];
    return names;
}
static NSArray *values(NSArray *items) {
    NSMutableArray *values = [NSMutableArray array];
    for (NSURLQueryItem *item in items) [values addObject:[item value] ? [item value] : (id)kCFNull];
    return values;
}
- (NSArray *)queryItems {
    return items(_CFURLComponentsCopyQueryItems(_parts));
}
- (void)setQueryItems:(NSArray *)items {
    if (items)
        _CFURLComponentsSetQueryItems(_parts, (CFArrayRef)names(items), (CFArrayRef)values(items));
    else
        [self setPercentEncodedQuery:nil];
}
- (NSArray *)percentEncodedQueryItems {
    return items(_CFURLComponentsCopyPercentEncodedQueryItems(_parts));
}
- (void)setPercentEncodedQueryItems:(NSArray *)items {
    if (!items) return [self setPercentEncodedQuery:nil];
    CHECK(_CFURLComponentsSetPercentEncodedQueryItems(_parts, (CFArrayRef)names(items), (CFArrayRef)values(items)),
          "an item has a character that is not encoded");
}
@end
