// SPDX-License-Identifier: Apache-2.0
// What a program can know of itself and of the computer.
#import "common.h"
#include <CoreFoundation/CFPriv.h>
#include <crt_externs.h>
#include <mach/mach_time.h>
#include <sys/sysctl.h>
#include <unistd.h>

NSNotificationName const NSProcessInfoThermalStateDidChangeNotification =
    @"NSProcessInfoThermalStateDidChangeNotification";
NSNotificationName const NSProcessInfoPowerStateDidChangeNotification = @"NSProcessInfoPowerStateDidChangeNotification";

static NSString *text(const char *text) {
    NSString *its = text ? [NSString stringWithUTF8String:text] : nil;
    return its ? its : [NSString stringWithCString:text ? text : "" encoding:NSISOLatin1StringEncoding];
}
static uint64_t asked(const char *name) {
    uint64_t value = 0;
    size_t size = sizeof(value);
    return sysctlbyname(name, &value, &size, NULL, 0) ? 0 : size == 4 ? (uint32_t)value : value;
}

// What a program does for as long as it holds this.
@interface __NSActivity : NSObject {
  @public
    NSActivityOptions options;
    NSString *reason;
}
@end
@implementation __NSActivity
- (void)dealloc {
    [reason release];
    [super dealloc];
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p: %#llx, \"%@\">", [self class], self, options, reason];
}
@end

@interface NSProcessInfo () {
    NSString *_name;
    BOOL _automatic;
}
@end
@implementation NSProcessInfo
@synthesize automaticTerminationSupportEnabled = _automatic;
+ (NSProcessInfo *)processInfo {
    static NSProcessInfo *info;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ info = [NSProcessInfo new]; });
    return info;
}
- (void)dealloc {
    [_name release];
    [super dealloc];
}
- (NSDictionary *)environment {
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    for (char **one = *_NSGetEnviron(); one && *one; one++) {
        char *is = strchr(*one, '=');
        if (!is) continue;
        NSString *name = [[[NSString alloc] initWithBytes:*one
                                                   length:(NSUInteger)(is - *one)
                                                 encoding:NSUTF8StringEncoding] autorelease];
        // The first of two of the same name is the one that `getenv` gives.
        if (name && ![all objectForKey:name]) [all setObject:text(is + 1) forKey:name];
    }
    return all;
}
- (NSArray *)arguments {
    NSMutableArray *all = [NSMutableArray array];
    for (int one = 0; one < *_NSGetArgc(); one++) [all addObject:text((*_NSGetArgv())[one])];
    return all;
}
- (NSString *)processName {
    @synchronized(self) {
        if (!_name) _name = [text(getprogname()) copy];
        return [[_name retain] autorelease];
    }
}
- (void)setProcessName:(NSString *)name {
    if (![name length]) return;
    @synchronized(self) {
        [_name autorelease];
        _name = [name copy];
    }
}
- (int)processIdentifier {
    return getpid();
}
- (NSString *)hostName {
    char name[256];
    return gethostname(name, sizeof(name)) || !*name ? @"localhost" : text(name);
}
- (NSString *)globallyUniqueString {
    CFUUIDRef uuid = CFUUIDCreate(NULL);
    NSString *one = [(id)CFUUIDCreateString(NULL, uuid) autorelease];
    CFRelease(uuid);
    return [NSString stringWithFormat:@"%@-%d-%016llX", one, getpid(), mach_absolute_time()];
}

- (NSOperatingSystemVersion)operatingSystemVersion {
    static NSOperatingSystemVersion version;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *known = [(id)_CFCopySystemVersionDictionary() autorelease];
        NSString *its = [known objectForKey:@"ProductVersion"];
        char asked[32] = "";
        size_t size = sizeof(asked) - 1;
        if (!its && !sysctlbyname("kern.osproductversion", asked, &size, NULL, 0)) its = text(asked);
        NSArray *parts = [its componentsSeparatedByString:@"."];
        NSInteger numbers[3] = {0};
        for (NSUInteger one = 0; one < MIN([parts count], 3); one++)
            numbers[one] = [[parts objectAtIndex:one] integerValue];
        version = (NSOperatingSystemVersion){numbers[0], numbers[1], numbers[2]};
    });
    return version;
}
- (NSString *)operatingSystemVersionString {
    NSDictionary *known = [(id)_CFCopySystemVersionDictionary() autorelease];
    NSString *build = [known objectForKey:@"ProductBuildVersion"];
    NSOperatingSystemVersion its = [self operatingSystemVersion];
    NSString *version = [NSString stringWithFormat:@"Version %ld.%ld", its.majorVersion, its.minorVersion];
    if (its.patchVersion) version = [version stringByAppendingFormat:@".%ld", its.patchVersion];
    return build ? [version stringByAppendingFormat:@" (Build %@)", build] : version;
}
- (BOOL)isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion)version {
    NSOperatingSystemVersion its = [self operatingSystemVersion];
    if (its.majorVersion != version.majorVersion) return its.majorVersion > version.majorVersion;
    if (its.minorVersion != version.minorVersion) return its.minorVersion > version.minorVersion;
    return its.patchVersion >= version.patchVersion;
}

- (NSUInteger)processorCount {
    return MAX(asked("hw.logicalcpu_max"), 1);
}
- (NSUInteger)activeProcessorCount {
    return MAX(asked("hw.logicalcpu"), 1);
}
- (unsigned long long)physicalMemory {
    return asked("hw.memsize");
}
- (NSTimeInterval)systemUptime {
    mach_timebase_info_data_t base;
    mach_timebase_info(&base);
    return (double)mach_absolute_time() * base.numer / base.denom / 1e9;
}

// There is nobody yet that would end a program early, turn the display off or let the computer sleep.
- (void)disableSuddenTermination {
}
- (void)enableSuddenTermination {
}
- (void)disableAutomaticTermination:(NSString *)reason {
}
- (void)enableAutomaticTermination:(NSString *)reason {
}
@end

@implementation NSProcessInfo (NSProcessInfoActivity)
- (id<NSObject>)beginActivityWithOptions:(NSActivityOptions)options reason:(NSString *)reason {
    CHECK([reason length], "there is no reason");
    __NSActivity *activity = [[__NSActivity new] autorelease];
    activity->options = options;
    activity->reason = [reason copy];
    return activity;
}
- (void)endActivity:(id<NSObject>)activity {
}
- (void)performActivityWithOptions:(NSActivityOptions)options
                            reason:(NSString *)reason
                        usingBlock:(void (^)(void))block {
    id activity = [self beginActivityWithOptions:options reason:reason];
    @try {
        block();
    } @finally { [self endActivity:activity]; }
}
@end
@implementation NSProcessInfo (NSUserInformation)
- (NSString *)userName {
    return NSUserName();
}
- (NSString *)fullUserName {
    return NSFullUserName();
}
@end
@implementation NSProcessInfo (NSProcessInfoThermalState)
- (NSProcessInfoThermalState)thermalState {
    return NSProcessInfoThermalStateNominal;
}
@end
@implementation NSProcessInfo (NSProcessInfoPowerState)
- (BOOL)isLowPowerModeEnabled {
    return NO;
}
@end
@implementation NSProcessInfo (NSProcessInfoPlatform)
- (BOOL)isMacCatalystApp {
    return NO;
}
- (BOOL)isiOSAppOnMac {
    return NO;
}
@end
