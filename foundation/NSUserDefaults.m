// SPDX-License-Identifier: Apache-2.0
// The settings of a program. CoreFoundation keeps them; what counts for this run alone is kept here.
//
// cfprefsd writes the files for all programs. Where it is not there, each change is written at once.
#import "keys.h"
#include <CoreFoundation/ForFoundationOnly.h>
#include <pthread.h>

NSString *const NSGlobalDomain = @"NSGlobalDomain";
NSString *const NSArgumentDomain = @"NSArgumentDomain";
NSString *const NSRegistrationDomain = @"NSRegistrationDomain";
NSNotificationName const NSUserDefaultsSizeLimitExceededNotification = @"NSUserDefaultsSizeLimitExceededNotification";
NSNotificationName const NSUserDefaultsDidChangeNotification = @"NSUserDefaultsDidChangeNotification";

// The domains of this run, by their names. All objects share them.
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableDictionary *of_this_run;

// `-name value` when the program was started. A value may be written as a property list.
static NSDictionary *from_arguments(void) {
    NSMutableDictionary *found = [NSMutableDictionary dictionary];
    NSArray *arguments = [[NSProcessInfo processInfo] arguments];
    for (NSUInteger one = 1; one + 1 < [arguments count]; one++) {
        NSString *name = [arguments objectAtIndex:one], *text = [arguments objectAtIndex:one + 1];
        if (![name hasPrefix:@"-"] || [name length] < 2) continue;
        id value = text;
        if ([text length] && strchr("({<\"", (char)[text characterAtIndex:0])) {
            CFDataRef data = (CFDataRef)[text dataUsingEncoding:NSUTF8StringEncoding];
            value = [(id)CFPropertyListCreateWithData(NULL, data, kCFPropertyListImmutable, NULL, NULL) autorelease];
            if (!value) value = text;
        }
        [found setObject:value forKey:[name substringFromIndex:1]];
        one++;
    }
    return found;
}
static NSDictionary *domain(NSString *name) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        of_this_run = [NSMutableDictionary new];
        [of_this_run setObject:from_arguments() forKey:NSArgumentDomain];
        [of_this_run setObject:@{} forKey:NSRegistrationDomain];
    });
    pthread_mutex_lock(&lock);
    NSDictionary *values = [[[of_this_run objectForKey:name] retain] autorelease];
    pthread_mutex_unlock(&lock);
    return values;
}
static void set_domain(NSString *name, NSDictionary *values) {
    domain(name);
    pthread_mutex_lock(&lock);
    if (values)
        [of_this_run setObject:[[values copy] autorelease] forKey:name];
    else
        [of_this_run removeObjectForKey:name];
    pthread_mutex_unlock(&lock);
}
static NSDictionary *kept(CFStringRef app, CFStringRef user, CFStringRef host) {
    return [(id)CFPreferencesCopyMultiple(NULL, app, user, host) autorelease];
}
static CFStringRef app_of(NSString *name) {
    return [name isEqualToString:NSGlobalDomain] ? kCFPreferencesAnyApplication : (CFStringRef)name;
}

@interface NSUserDefaults () {
    CFStringRef _app;
}
@end
@implementation NSUserDefaults
static NSUserDefaults *standard;
+ (NSUserDefaults *)standardUserDefaults {
    pthread_mutex_lock(&lock);
    if (!standard) standard = [[self alloc] initWithSuiteName:nil];
    pthread_mutex_unlock(&lock);
    return standard;
}
+ (void)resetStandardUserDefaults {
    CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication);
}
- (instancetype)init {
    return [self initWithSuiteName:nil];
}
- (instancetype)initWithSuiteName:(NSString *)name {
    CFStringRef own = CFBundleGetIdentifier(CFBundleGetMainBundle());
    if ([name isEqualToString:NSGlobalDomain] || (own && name && [name isEqualToString:(NSString *)own])) {
        [self release];
        return nil;
    }
    if ((self = [super init]))
        _app = [name length] ? (CFStringRef)[name copy] : CFRetain(kCFPreferencesCurrentApplication);
    return self;
}
- (void)dealloc {
    if (_app) CFRelease(_app);
    [super dealloc];
}

#pragma mark Reading

- (id)objectForKey:(NSString *)key {
    if (!key) return nil;
    id value = [domain(NSArgumentDomain) objectForKey:key];
    if (!value) value = [(id)CFPreferencesCopyAppValue((CFStringRef)key, _app) autorelease];
    if (value) return value;
    for (NSString *name in [self volatileDomainNames]) {
        if ([name isEqualToString:NSArgumentDomain] || [name isEqualToString:NSRegistrationDomain]) continue;
        if ((value = [domain(name) objectForKey:key])) return value;
    }
    return [domain(NSRegistrationDomain) objectForKey:key];
}
static id of_kind(id value, Class class) { return [value isKindOfClass:class] ? value : nil; }
static id number_in(id value) {
    return [value isKindOfClass:[NSNumber class]] || [value isKindOfClass:[NSString class]] ? value : nil;
}
- (NSString *)stringForKey:(NSString *)key {
    id value = [self objectForKey:key];
    return [value isKindOfClass:[NSNumber class]] ? [value stringValue] : of_kind(value, [NSString class]);
}
- (NSArray *)arrayForKey:(NSString *)key {
    return of_kind([self objectForKey:key], [NSArray class]);
}
- (NSDictionary *)dictionaryForKey:(NSString *)key {
    return of_kind([self objectForKey:key], [NSDictionary class]);
}
- (NSURL *)URLForKey:(NSString *)key {
    id value = [self objectForKey:key];
    if ([value isKindOfClass:[NSData class]])
        return [NSKeyedUnarchiver unarchivedObjectOfClass:[NSURL class] fromData:value error:NULL];
    if (![value isKindOfClass:[NSString class]]) return nil;
    return [NSURL fileURLWithPath:[value stringByExpandingTildeInPath]];
}
- (NSData *)dataForKey:(NSString *)key {
    return of_kind([self objectForKey:key], [NSData class]);
}
- (NSArray *)stringArrayForKey:(NSString *)key {
    NSArray *values = [self arrayForKey:key];
    for (id one in values)
        if (![one isKindOfClass:[NSString class]]) return nil;
    return values;
}
- (NSInteger)integerForKey:(NSString *)key {
    return [number_in([self objectForKey:key]) integerValue];
}
- (float)floatForKey:(NSString *)key {
    return [number_in([self objectForKey:key]) floatValue];
}
- (double)doubleForKey:(NSString *)key {
    return [number_in([self objectForKey:key]) doubleValue];
}
- (BOOL)boolForKey:(NSString *)key {
    return [number_in([self objectForKey:key]) boolValue];
}
- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithDictionary:domain(NSRegistrationDomain)];
    const CFStringRef user = kCFPreferencesCurrentUser, every = kCFPreferencesAnyUser, here = kCFPreferencesCurrentHost,
                      any = kCFPreferencesAnyHost;
    // What counts most comes last.
    [all addEntriesFromDictionary:kept(kCFPreferencesAnyApplication, every, here)];
    [all addEntriesFromDictionary:kept(_app, every, here)];
    [all addEntriesFromDictionary:kept(kCFPreferencesAnyApplication, user, any)];
    [all addEntriesFromDictionary:kept(kCFPreferencesAnyApplication, user, here)];
    [all addEntriesFromDictionary:kept(_app, user, any)];
    [all addEntriesFromDictionary:kept(_app, user, here)];
    [all addEntriesFromDictionary:domain(NSArgumentDomain)];
    return all;
}
- (id)valueForKey:(NSString *)key {
    return [key hasPrefix:@"@"] ? [super valueForKey:[key substringFromIndex:1]] : [self objectForKey:key];
}

#pragma mark Changing

- (void)setObject:(id)value forKey:(NSString *)key {
    CHECK(key, "there is no key");
    CHECK(!value || CFPropertyListIsValid(value, kCFPropertyListBinaryFormat_v1_0),
          "the value is not one of a property list");
    value = [[value copy] autorelease];
    _NSSay(self, key, NSKeyValueChangeSetting, nil, ^{
        CFPreferencesSetAppValue((CFStringRef)key, value, _app);
        // The service writes the file in the background. Without it nobody else would.
        if (!_CFPreferencesServiceVersion()) CFPreferencesAppSynchronize(_app);
    });
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self];
}
- (void)removeObjectForKey:(NSString *)key {
    [self setObject:nil forKey:key];
}
- (void)setValue:(id)value forKey:(NSString *)key {
    [self setObject:value forKey:key];
}
- (void)setInteger:(NSInteger)value forKey:(NSString *)key {
    [self setObject:@(value) forKey:key];
}
- (void)setFloat:(float)value forKey:(NSString *)key {
    [self setObject:@(value) forKey:key];
}
- (void)setDouble:(double)value forKey:(NSString *)key {
    [self setObject:@(value) forKey:key];
}
// A file as its path, so that it can be read by anyone, and what else there is as an archive.
- (void)setURL:(NSURL *)url forKey:(NSString *)key {
    if (!url) return [self removeObjectForKey:key];
    [self setObject:[url isFileURL] ? [[[url path] stringByStandardizingPath] stringByAbbreviatingWithTildeInPath]
                                    : (id)[NSKeyedArchiver archivedDataWithRootObject:url]
             forKey:key];
}
- (void)setBool:(BOOL)value forKey:(NSString *)key {
    [self setObject:value ? @YES : @NO forKey:key];
}
- (BOOL)synchronize {
    return CFPreferencesAppSynchronize(_app);
}

#pragma mark Domains

- (void)registerDefaults:(NSDictionary *)values {
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithDictionary:domain(NSRegistrationDomain)];
    [all addEntriesFromDictionary:values];
    set_domain(NSRegistrationDomain, all);
}
- (void)addSuiteNamed:(NSString *)name {
    CHECK(name, "there is no name");
    CFPreferencesAddSuitePreferencesToApp(_app, app_of(name));
}
- (void)removeSuiteNamed:(NSString *)name {
    CHECK(name, "there is no name");
    CFPreferencesRemoveSuitePreferencesFromApp(_app, app_of(name));
}
- (NSArray *)volatileDomainNames {
    domain(NSArgumentDomain);
    pthread_mutex_lock(&lock);
    NSArray *names = [of_this_run allKeys];
    pthread_mutex_unlock(&lock);
    return names;
}
- (NSDictionary *)volatileDomainForName:(NSString *)name {
    NSDictionary *values = domain(name);
    return values ? values : @{};
}
- (void)setVolatileDomain:(NSDictionary *)values forName:(NSString *)name {
    CHECK(name, "there is no name");
    set_domain(name, values);
}
- (void)removeVolatileDomainForName:(NSString *)name {
    if (name) set_domain(name, nil);
}
- (NSDictionary *)persistentDomainForName:(NSString *)name {
    if (!name) return nil;
    NSDictionary *values = kept(app_of(name), kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    return [values count] ? values : nil;
}
- (void)setPersistentDomain:(NSDictionary *)values forName:(NSString *)name {
    CHECK(name, "there is no name");
    NSMutableArray *gone = [NSMutableArray arrayWithArray:[[self persistentDomainForName:name] allKeys]];
    [gone removeObjectsInArray:[values allKeys]];
    CFStringRef app = app_of(name);
    CFPreferencesSetMultiple((CFDictionaryRef)values, (CFArrayRef)gone, app, kCFPreferencesCurrentUser,
                             kCFPreferencesAnyHost);
    CFPreferencesSynchronize(app, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPreferencesAppSynchronize(app);
    [[NSNotificationCenter defaultCenter] postNotificationName:NSUserDefaultsDidChangeNotification object:self];
}
- (void)removePersistentDomainForName:(NSString *)name {
    [self setPersistentDomain:@{} forName:name];
}
// Nobody manages the settings of others here.
- (BOOL)objectIsForcedForKey:(NSString *)key {
    return NO;
}
- (BOOL)objectIsForcedForKey:(NSString *)key inDomain:(NSString *)domain {
    return NO;
}
@end
