// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSNotification.h>
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSDictionary<KeyType, ObjectType>, NSError, NSNumber, NSString, NSURL;
NS_ASSUME_NONNULL_BEGIN

#define NSLocalizedString(key, comment) [NSBundle.mainBundle localizedStringForKey:(key) value:@"" table:nil]
#define NSLocalizedStringFromTable(key, tbl, comment) \
    [NSBundle.mainBundle localizedStringForKey:(key) value:@"" table:(tbl)]
#define NSLocalizedStringFromTableInBundle(key, tbl, bundle, comment) \
    [bundle localizedStringForKey:(key) value:@"" table:(tbl)]
#define NSLocalizedStringWithDefaultValue(key, tbl, bundle, val, comment) \
    [bundle localizedStringForKey:(key) value:(val) table:(tbl)]

NS_ENUM(NSUInteger) {
    NSBundleExecutableArchitectureI386 = 0x00000007,
    NSBundleExecutableArchitecturePPC = 0x00000012,
    NSBundleExecutableArchitectureX86_64 = 0x01000007,
    NSBundleExecutableArchitecturePPC64 = 0x01000012,
    NSBundleExecutableArchitectureARM64 = 0x0100000c
};

@interface NSBundle : NSObject
@property (class, readonly, strong) NSBundle *mainBundle;
+ (nullable instancetype)bundleWithPath:(NSString *)path;
- (nullable instancetype)initWithPath:(NSString *)path NS_DESIGNATED_INITIALIZER;
+ (nullable instancetype)bundleWithURL:(NSURL *)url;
- (nullable instancetype)initWithURL:(NSURL *)url;
+ (NSBundle *)bundleForClass:(Class)aClass;
+ (nullable NSBundle *)bundleWithIdentifier:(NSString *)identifier;
@property (class, readonly, copy) NSArray<NSBundle *> *allBundles;
@property (class, readonly, copy) NSArray<NSBundle *> *allFrameworks;

- (BOOL)load;
@property (readonly, getter=isLoaded) BOOL loaded;
- (BOOL)unload;
- (BOOL)preflightAndReturnError:(NSError **)error;
- (BOOL)loadAndReturnError:(NSError **)error;

@property (readonly, copy) NSURL *bundleURL;
@property (nullable, readonly, copy) NSURL *resourceURL;
@property (nullable, readonly, copy) NSURL *executableURL;
- (nullable NSURL *)URLForAuxiliaryExecutable:(NSString *)name;
@property (nullable, readonly, copy) NSURL *privateFrameworksURL;
@property (nullable, readonly, copy) NSURL *sharedFrameworksURL;
@property (nullable, readonly, copy) NSURL *sharedSupportURL;
@property (nullable, readonly, copy) NSURL *builtInPlugInsURL;
@property (nullable, readonly, copy) NSURL *appStoreReceiptURL;
@property (readonly, copy) NSString *bundlePath;
@property (nullable, readonly, copy) NSString *resourcePath;
@property (nullable, readonly, copy) NSString *executablePath;
- (nullable NSString *)pathForAuxiliaryExecutable:(NSString *)name;
@property (nullable, readonly, copy) NSString *privateFrameworksPath;
@property (nullable, readonly, copy) NSString *sharedFrameworksPath;
@property (nullable, readonly, copy) NSString *sharedSupportPath;
@property (nullable, readonly, copy) NSString *builtInPlugInsPath;

+ (nullable NSURL *)URLForResource:(nullable NSString *)name
                     withExtension:(nullable NSString *)extension
                      subdirectory:(nullable NSString *)subpath
                   inBundleWithURL:(NSURL *)url;
+ (nullable NSArray<NSURL *> *)URLsForResourcesWithExtension:(nullable NSString *)extension
                                                subdirectory:(nullable NSString *)subpath
                                             inBundleWithURL:(NSURL *)url;
- (nullable NSURL *)URLForResource:(nullable NSString *)name withExtension:(nullable NSString *)extension;
- (nullable NSURL *)URLForResource:(nullable NSString *)name
                     withExtension:(nullable NSString *)extension
                      subdirectory:(nullable NSString *)subpath;
- (nullable NSURL *)URLForResource:(nullable NSString *)name
                     withExtension:(nullable NSString *)extension
                      subdirectory:(nullable NSString *)subpath
                      localization:(nullable NSString *)localization;
- (nullable NSArray<NSURL *> *)URLsForResourcesWithExtension:(nullable NSString *)extension
                                                subdirectory:(nullable NSString *)subpath;
- (nullable NSArray<NSURL *> *)URLsForResourcesWithExtension:(nullable NSString *)extension
                                                subdirectory:(nullable NSString *)subpath
                                                localization:(nullable NSString *)localization;
+ (nullable NSString *)pathForResource:(nullable NSString *)name
                                ofType:(nullable NSString *)extension
                           inDirectory:(NSString *)bundle;
+ (NSArray<NSString *> *)pathsForResourcesOfType:(nullable NSString *)extension inDirectory:(NSString *)bundle;
- (nullable NSString *)pathForResource:(nullable NSString *)name ofType:(nullable NSString *)extension;
- (nullable NSString *)pathForResource:(nullable NSString *)name
                                ofType:(nullable NSString *)extension
                           inDirectory:(nullable NSString *)subpath;
- (nullable NSString *)pathForResource:(nullable NSString *)name
                                ofType:(nullable NSString *)extension
                           inDirectory:(nullable NSString *)subpath
                       forLocalization:(nullable NSString *)localization;
- (NSArray<NSString *> *)pathsForResourcesOfType:(nullable NSString *)extension
                                     inDirectory:(nullable NSString *)subpath;
- (NSArray<NSString *> *)pathsForResourcesOfType:(nullable NSString *)extension
                                     inDirectory:(nullable NSString *)subpath
                                 forLocalization:(nullable NSString *)localization;
- (NSString *)localizedStringForKey:(NSString *)key
                              value:(nullable NSString *)value
                              table:(nullable NSString *)table NS_FORMAT_ARGUMENT(1);

@property (nullable, readonly, copy) NSString *bundleIdentifier;
@property (nullable, readonly, copy) NSDictionary<NSString *, id> *infoDictionary;
@property (nullable, readonly, copy) NSDictionary<NSString *, id> *localizedInfoDictionary;
- (nullable id)objectForInfoDictionaryKey:(NSString *)key;
- (nullable Class)classNamed:(NSString *)name;
@property (nullable, readonly) Class principalClass;

@property (readonly, copy) NSArray<NSString *> *preferredLocalizations;
@property (readonly, copy) NSArray<NSString *> *localizations;
@property (nullable, readonly, copy) NSString *developmentLocalization;
+ (NSArray<NSString *> *)preferredLocalizationsFromArray:(NSArray<NSString *> *)localizations;
+ (NSArray<NSString *> *)preferredLocalizationsFromArray:(NSArray<NSString *> *)localizations
                                          forPreferences:(nullable NSArray<NSString *> *)languages;
@property (nullable, readonly, copy) NSArray<NSNumber *> *executableArchitectures;
@end

FOUNDATION_EXPORT NSNotificationName const NSBundleDidLoadNotification;
FOUNDATION_EXPORT NSString *const NSLoadedClasses;

NS_ASSUME_NONNULL_END
