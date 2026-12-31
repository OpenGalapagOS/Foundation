// SPDX-License-Identifier: Apache-2.0
// Apps, frameworks and other folders with an Info.plist. CoreFoundation finds what is in them; there is one object
// for each bundle of it.
#import "files.h"
#include <CoreFoundation/CFBundlePriv.h>
#include <dlfcn.h>
#include <limits.h>
#include <pthread.h>

NSNotificationName const NSBundleDidLoadNotification = @"NSBundleDidLoadNotification";
NSString *const NSLoadedClasses = @"NSLoadedClasses";

@interface NSBundle () {
    CFBundleRef _bundle;
}
@end

#define TEXT(object) ((CFStringRef)(object))
static id given(CFTypeRef object) { return [(id)object autorelease]; }
static NSString *path_of(NSURL *url) { return [url path]; }

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static CFMutableDictionaryRef made; // The object of each bundle, for as long as the program runs.

@implementation NSBundle
static NSBundle *bundle_of(CFBundleRef its, NSBundle *fresh) {
    if (!its) return nil;
    pthread_mutex_lock(&lock);
    if (!made) made = CFDictionaryCreateMutable(NULL, 0, NULL, NULL);
    NSBundle *bundle = (NSBundle *)CFDictionaryGetValue(made, its);
    if (!bundle) {
        bundle = fresh ? [fresh retain] : class_createInstance([NSBundle class], 0);
        bundle->_bundle = (CFBundleRef)CFRetain(its);
        CFDictionarySetValue(made, its, bundle);
    }
    pthread_mutex_unlock(&lock);
    return bundle;
}
+ (NSBundle *)mainBundle {
    return bundle_of(CFBundleGetMainBundle(), nil);
}
- (instancetype)initWithPath:(NSString *)path {
    BOOL folder = NO;
    CFBundleRef its = NULL;
    if ([[NSFileManager defaultManager] fileExistsAtPath:path isDirectory:&folder] && folder) {
        // A path that is relative is so to the folder the program is in now.
        if (![path isAbsolutePath])
            path = [[[NSFileManager defaultManager] currentDirectoryPath] stringByAppendingPathComponent:path];
        its = CFBundleCreate(NULL, (CFURLRef)[NSURL fileURLWithPath:path isDirectory:YES]);
    }
    NSBundle *bundle = [bundle_of(its, self) retain];
    if (its) CFRelease(its);
    [self release];
    return bundle;
}
- (instancetype)initWithURL:(NSURL *)url {
    return [self initWithPath:[url isFileURL] ? [url path] : nil];
}
+ (instancetype)bundleWithPath:(NSString *)path {
    return [[[self alloc] initWithPath:path] autorelease];
}
+ (instancetype)bundleWithURL:(NSURL *)url {
    return [[[self alloc] initWithURL:url] autorelease];
}
- (void)dealloc {
    if (_bundle) CFRelease(_bundle);
    [super dealloc];
}
+ (NSBundle *)bundleForClass:(Class)class {
    const char *image = class ? class_getImageName(class) : NULL;
    CFURLRef url =
        image ? CFURLCreateFromFileSystemRepresentation(NULL, (const UInt8 *)image, (CFIndex)strlen(image), false)
              : NULL;
    CFURLRef folder = url ? _CFBundleCopyBundleURLForExecutableURL(url) : NULL;
    NSBundle *bundle = folder ? [self bundleWithURL:(NSURL *)folder] : nil;
    if (folder) CFRelease(folder);
    if (url) CFRelease(url);
    return bundle ? bundle : [self mainBundle];
}
+ (NSBundle *)bundleWithIdentifier:(NSString *)identifier {
    return identifier ? bundle_of(CFBundleGetBundleWithIdentifier(TEXT(identifier)), nil) : nil;
}
static NSArray *all(BOOL frameworks) {
    NSMutableArray *some = [NSMutableArray array];
    for (id its in given(_CFBundleCopyAllBundles())) {
        NSBundle *bundle = bundle_of((CFBundleRef)its, nil);
        if ([[[bundle bundlePath] pathExtension] isEqualToString:@"framework"] == frameworks) [some addObject:bundle];
    }
    if (!frameworks && ![some containsObject:[NSBundle mainBundle]]) [some addObject:[NSBundle mainBundle]];
    return some;
}
+ (NSArray *)allBundles {
    return all(NO);
}
+ (NSArray *)allFrameworks {
    return all(YES);
}
- (NSString *)description {
    return [NSString stringWithFormat:@"%@ <%@> (%s)", [self class], [self bundlePath],
                                      [self isLoaded] ? "loaded" : "not yet loaded"];
}

#pragma mark Its code

- (BOOL)isLoaded {
    return CFBundleIsExecutableLoaded(_bundle);
}
- (BOOL)loadAndReturnError:(NSError **)error {
    if ([self isLoaded]) return YES;
    CFErrorRef failed = NULL;
    BOOL well = CFBundleLoadExecutableAndReturnError(_bundle, &failed);
    [(id)failed autorelease];
    if (!well) FAIL(error, (NSError *)failed);
    NSMutableArray *names = [NSMutableArray array];
    unsigned count = 0;
    const char **classes = objc_copyClassNamesForImage([[self executablePath] fileSystemRepresentation], &count);
    for (unsigned one = 0; one < count; one++) [names addObject:[NSString stringWithUTF8String:classes[one]]];
    free(classes);
    [[NSNotificationCenter defaultCenter] postNotificationName:NSBundleDidLoadNotification
                                                        object:self
                                                      userInfo:@{NSLoadedClasses : names}];
    return YES;
}
- (BOOL)load {
    return [self loadAndReturnError:NULL];
}
- (BOOL)preflightAndReturnError:(NSError **)error {
    CFErrorRef failed = NULL;
    BOOL well = CFBundlePreflightExecutable(_bundle, &failed);
    [(id)failed autorelease];
    if (!well) FAIL(error, (NSError *)failed);
    return YES;
}
- (BOOL)unload {
    // The classes of a program stay for as long as it runs.
    return NO;
}
- (Class)classNamed:(NSString *)name {
    [self load];
    Class class = name ? NSClassFromString(name) : Nil;
    const char *image = class ? class_getImageName(class) : NULL;
    NSString *its = [self executablePath];
    if (!image || !its) return Nil;
    char one[PATH_MAX], other[PATH_MAX];
    BOOL same = !strcmp(image, [its fileSystemRepresentation]) ||
                (realpath(image, one) && realpath([its fileSystemRepresentation], other) && !strcmp(one, other));
    return same ? class : Nil;
}
- (Class)principalClass {
    if (![self load]) return Nil;
    NSString *name = [self objectForInfoDictionaryKey:@"NSPrincipalClass"];
    if ([name isKindOfClass:[NSString class]] && [name length]) return NSClassFromString(name);
    unsigned count = 0;
    const char **classes = objc_copyClassNamesForImage([[self executablePath] fileSystemRepresentation], &count);
    Class first = count ? objc_getClass(classes[0]) : Nil;
    free(classes);
    return first;
}
- (NSArray *)executableArchitectures {
    return given(CFBundleCopyExecutableArchitectures(_bundle));
}

#pragma mark Its places

- (NSURL *)bundleURL {
    return given(CFBundleCopyBundleURL(_bundle));
}
- (NSString *)bundlePath {
    return path_of([self bundleURL]);
}
#define PLACE(name, Name) \
    -(NSURL *)name##URL { \
        return [given(CFBundleCopy##Name##URL(_bundle)) absoluteURL]; \
    } \
    -(NSString *)name##Path { \
        return path_of([self name##URL]); \
    }
// clang-format off
PLACE(executable, Executable)
PLACE(privateFrameworks, PrivateFrameworks)
PLACE(sharedFrameworks, SharedFrameworks)
PLACE(sharedSupport, SharedSupport)
PLACE(builtInPlugIns, BuiltInPlugIns)
// clang-format on
- (NSURL *)resourceURL {
    return [given(CFBundleCopyResourcesDirectoryURL(_bundle)) absoluteURL];
}
- (NSString *)resourcePath {
    return path_of([self resourceURL]);
}
- (NSURL *)URLForAuxiliaryExecutable:(NSString *)name {
    return name ? [given(CFBundleCopyAuxiliaryExecutableURL(_bundle, TEXT(name))) absoluteURL] : nil;
}
- (NSString *)pathForAuxiliaryExecutable:(NSString *)name {
    return path_of([self URLForAuxiliaryExecutable:name]);
}
- (NSURL *)appStoreReceiptURL {
    return [NSURL fileURLWithPath:[[self bundlePath] stringByAppendingString:@"/Contents/_MASReceipt/receipt"]
                      isDirectory:NO];
}

#pragma mark Its resources

+ (NSURL *)URLForResource:(NSString *)name
            withExtension:(NSString *)extension
             subdirectory:(NSString *)subpath
          inBundleWithURL:(NSURL *)url {
    return [given(CFBundleCopyResourceURLInDirectory((CFURLRef)url, TEXT(name), TEXT(extension), TEXT(subpath)))
        absoluteURL];
}
+ (NSArray *)URLsForResourcesWithExtension:(NSString *)extension
                              subdirectory:(NSString *)subpath
                           inBundleWithURL:(NSURL *)url {
    return given(CFBundleCopyResourceURLsOfTypeInDirectory((CFURLRef)url, TEXT(extension), TEXT(subpath)));
}
- (NSURL *)URLForResource:(NSString *)name
            withExtension:(NSString *)extension
             subdirectory:(NSString *)subpath
             localization:(NSString *)localization {
    CFURLRef url = localization ? CFBundleCopyResourceURLForLocalization(_bundle, TEXT(name), TEXT(extension),
                                                                         TEXT(subpath), TEXT(localization))
                                : CFBundleCopyResourceURL(_bundle, TEXT(name), TEXT(extension), TEXT(subpath));
    return [given(url) absoluteURL];
}
- (NSURL *)URLForResource:(NSString *)name withExtension:(NSString *)extension subdirectory:(NSString *)subpath {
    return [self URLForResource:name withExtension:extension subdirectory:subpath localization:nil];
}
- (NSURL *)URLForResource:(NSString *)name withExtension:(NSString *)extension {
    return [self URLForResource:name withExtension:extension subdirectory:nil localization:nil];
}
- (NSArray *)URLsForResourcesWithExtension:(NSString *)extension
                              subdirectory:(NSString *)subpath
                              localization:(NSString *)localization {
    CFArrayRef urls = localization ? CFBundleCopyResourceURLsOfTypeForLocalization(_bundle, TEXT(extension),
                                                                                   TEXT(subpath), TEXT(localization))
                                   : CFBundleCopyResourceURLsOfType(_bundle, TEXT(extension), TEXT(subpath));
    return given(urls);
}
- (NSArray *)URLsForResourcesWithExtension:(NSString *)extension subdirectory:(NSString *)subpath {
    return [self URLsForResourcesWithExtension:extension subdirectory:subpath localization:nil];
}

static NSArray *paths_of(NSArray *urls) {
    NSMutableArray *paths = [NSMutableArray array];
    for (NSURL *url in urls) [paths addObject:[url path]];
    return paths;
}
+ (NSString *)pathForResource:(NSString *)name ofType:(NSString *)extension inDirectory:(NSString *)bundle {
    NSURL *url = [NSURL fileURLWithPath:bundle isDirectory:YES];
    return path_of([self URLForResource:name withExtension:extension subdirectory:nil inBundleWithURL:url]);
}
+ (NSArray *)pathsForResourcesOfType:(NSString *)extension inDirectory:(NSString *)bundle {
    NSURL *url = [NSURL fileURLWithPath:bundle isDirectory:YES];
    return paths_of([self URLsForResourcesWithExtension:extension subdirectory:nil inBundleWithURL:url]);
}
- (NSString *)pathForResource:(NSString *)name
                       ofType:(NSString *)extension
                  inDirectory:(NSString *)subpath
              forLocalization:(NSString *)localization {
    return path_of([self URLForResource:name withExtension:extension subdirectory:subpath localization:localization]);
}
- (NSString *)pathForResource:(NSString *)name ofType:(NSString *)extension inDirectory:(NSString *)subpath {
    return [self pathForResource:name ofType:extension inDirectory:subpath forLocalization:nil];
}
- (NSString *)pathForResource:(NSString *)name ofType:(NSString *)extension {
    return [self pathForResource:name ofType:extension inDirectory:nil forLocalization:nil];
}
- (NSArray *)pathsForResourcesOfType:(NSString *)extension
                         inDirectory:(NSString *)subpath
                     forLocalization:(NSString *)localization {
    return paths_of([self URLsForResourcesWithExtension:extension subdirectory:subpath localization:localization]);
}
- (NSArray *)pathsForResourcesOfType:(NSString *)extension inDirectory:(NSString *)subpath {
    return [self pathsForResourcesOfType:extension inDirectory:subpath forLocalization:nil];
}
- (NSString *)localizedStringForKey:(NSString *)key value:(NSString *)value table:(NSString *)table {
    if (!key) return value ? value : @"";
    if (![table length]) table = nil;
    return given(CFBundleCopyLocalizedString(_bundle, TEXT(key), TEXT(value), TEXT(table)));
}

#pragma mark What it says of itself

- (NSString *)bundleIdentifier {
    return (NSString *)CFBundleGetIdentifier(_bundle);
}
- (NSDictionary *)infoDictionary {
    return (NSDictionary *)CFBundleGetInfoDictionary(_bundle);
}
- (NSDictionary *)localizedInfoDictionary {
    return (NSDictionary *)CFBundleGetLocalInfoDictionary(_bundle);
}
- (id)objectForInfoDictionaryKey:(NSString *)key {
    return key ? (id)CFBundleGetValueForInfoDictionaryKey(_bundle, TEXT(key)) : nil;
}
- (NSArray *)localizations {
    return given(CFBundleCopyBundleLocalizations(_bundle));
}
- (NSString *)developmentLocalization {
    return (NSString *)CFBundleGetDevelopmentRegion(_bundle);
}
- (NSArray *)preferredLocalizations {
    return [NSBundle preferredLocalizationsFromArray:[self localizations]];
}
+ (NSArray *)preferredLocalizationsFromArray:(NSArray *)localizations {
    return given(CFBundleCopyPreferredLocalizationsFromArray((CFArrayRef)localizations));
}
+ (NSArray *)preferredLocalizationsFromArray:(NSArray *)localizations forPreferences:(NSArray *)languages {
    return given(CFBundleCopyLocalizationsForPreferences((CFArrayRef)localizations, (CFArrayRef)languages));
}
@end
