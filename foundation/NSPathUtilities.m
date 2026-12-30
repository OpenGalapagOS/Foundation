// SPDX-License-Identifier: Apache-2.0
// Strings that are paths, and where macOS keeps what.
#import "common.h"
#include <CoreFoundation/CFPriv.h>
#include <limits.h>
#include <pwd.h>
#include <sysdir.h>
#include <unistd.h>

#define STRING ((CFStringRef)self)

// The names of a path, without the slashes.
static NSMutableArray *names(NSString *path) {
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *name in [path componentsSeparatedByString:@"/"])
        if ([name length]) [names addObject:name];
    return names;
}
static NSString *joined(BOOL absolute, NSArray *names) {
    NSString *path = [names componentsJoinedByString:@"/"];
    return absolute ? [@"/" stringByAppendingString:path] : path;
}
// Where the extension begins in a name, after its dot.
static NSUInteger extension(NSString *name) {
    NSUInteger dot = [name rangeOfString:@"." options:NSBackwardsSearch].location;
    if (dot == NSNotFound || dot == 0 || dot + 1 == [name length]) return NSNotFound;
    // A name with a space after its last dot has none.
    return [name rangeOfString:@" " options:0 range:NSMakeRange(dot, [name length] - dot)].length ? NSNotFound
                                                                                                  : dot + 1;
}

@implementation NSString (NSStringPathExtensions)
+ (NSString *)pathWithComponents:(NSArray *)components {
    BOOL absolute = [[components firstObject] hasPrefix:@"/"];
    return joined(absolute, names([components componentsJoinedByString:@"/"]));
}
- (NSArray *)pathComponents {
    NSMutableArray *components = names(self);
    BOOL some = [components count] != 0;
    if ([self hasPrefix:@"/"]) [components insertObject:@"/" atIndex:0];
    if (some && [self hasSuffix:@"/"]) [components addObject:@"/"];
    return components;
}
- (BOOL)isAbsolutePath {
    return [self hasPrefix:@"/"] || [self hasPrefix:@"~"];
}
- (NSString *)lastPathComponent {
    NSString *last = [names(self) lastObject];
    return last ? last : [self length] ? @"/" : @"";
}
- (NSString *)stringByDeletingLastPathComponent {
    NSMutableArray *components = names(self);
    if ([components count]) [components removeLastObject];
    return joined([self hasPrefix:@"/"], components);
}
- (NSString *)stringByAppendingPathComponent:(NSString *)component {
    CHECK(component, "there is no component");
    if (![self length]) return joined([component hasPrefix:@"/"], names(component));
    return joined([self hasPrefix:@"/"], [names(self) arrayByAddingObjectsFromArray:names(component)]);
}
- (NSString *)pathExtension {
    NSString *name = [self lastPathComponent];
    NSUInteger start = extension(name);
    return start == NSNotFound ? @"" : [name substringFromIndex:start];
}
- (NSString *)stringByDeletingPathExtension {
    NSMutableArray *components = names(self);
    NSString *name = [components lastObject];
    NSUInteger start = extension(name);
    if (name && start != NSNotFound)
        [components replaceObjectAtIndex:[components count] - 1 withObject:[name substringToIndex:start - 1]];
    return joined([self hasPrefix:@"/"], components);
}
- (NSString *)stringByAppendingPathExtension:(NSString *)extension {
    CHECK(extension, "there is no extension");
    NSArray *components = names(self);
    if (![components count] || [extension rangeOfString:@"/"].length) return nil;
    return [joined([self hasPrefix:@"/"], components) stringByAppendingFormat:@".%@", extension];
}
- (NSArray *)stringsByAppendingPaths:(NSArray *)paths {
    NSMutableArray *all = [NSMutableArray array];
    for (NSString *path in paths) [all addObject:[self stringByAppendingPathComponent:path]];
    return all;
}

#pragma mark Homes and links

- (NSString *)stringByAbbreviatingWithTildeInPath {
    NSString *path = joined([self hasPrefix:@"/"], names(self)), *home = NSHomeDirectory();
    if ([path isEqualToString:home]) return @"~";
    if ([home length] < 2 || ![path hasPrefix:[home stringByAppendingString:@"/"]]) return path;
    return [@"~" stringByAppendingString:[path substringFromIndex:[home length]]];
}
- (NSString *)stringByExpandingTildeInPath {
    if (![self hasPrefix:@"~"]) return joined([self hasPrefix:@"/"], names(self));
    NSMutableArray *components = names(self);
    NSString *name = [[components objectAtIndex:0] substringFromIndex:1];
    NSString *home = [name length] ? NSHomeDirectoryForUser(name) : NSHomeDirectory();
    if (!home) return joined(NO, components);
    [components removeObjectAtIndex:0];
    return [home stringByAppendingPathComponent:joined(NO, components)];
}
- (NSString *)stringByResolvingSymlinksInPath {
    NSString *path = [self stringByExpandingTildeInPath];
    if (![path hasPrefix:@"/"]) return path;
    NSMutableArray *left = names(path);
    NSString *done = @"/";
    char target[PATH_MAX];
    for (int links = 0;[left count];) {
        NSString *name = [[[left objectAtIndex:0] retain] autorelease];
        [left removeObjectAtIndex:0];
        if ([name isEqualToString:@"."]) continue;
        if ([name isEqualToString:@".."]) {
            done = [done stringByDeletingLastPathComponent];
            continue;
        }
        NSString *next = [done stringByAppendingPathComponent:name];
        ssize_t length = readlink([next fileSystemRepresentation], target, sizeof(target) - 1);
        // One that goes round in circles stays as it is.
        if (length <= 0 || ++links > 32) {
            done = next;
            continue;
        }
        target[length] = 0;
        NSString *to = [NSString stringWithUTF8String:target];
        if ([to hasPrefix:@"/"]) done = @"/";
        [left replaceObjectsInRange:NSMakeRange(0, 0) withObjectsFromArray:names(to)];
    }
    // macOS keeps these three in /private and says it without.
    if ([done hasPrefix:@"/private/"]) {
        NSString *shorter = [done substringFromIndex:8];
        if (access([shorter fileSystemRepresentation], F_OK) == 0) return shorter;
    }
    return done;
}
- (NSString *)stringByStandardizingPath {
    return [self stringByResolvingSymlinksInPath];
}

- (BOOL)getFileSystemRepresentation:(char *)buffer maxLength:(NSUInteger)size {
    return CFStringGetFileSystemRepresentation(STRING, buffer, (CFIndex)size);
}
- (const char *)fileSystemRepresentation {
    NSUInteger size = (NSUInteger)CFStringGetMaximumSizeOfFileSystemRepresentation(STRING);
    NSMutableData *room = [NSMutableData dataWithLength:size];
    if (![self length] || ![self getFileSystemRepresentation:[room mutableBytes] maxLength:size])
        _CFObjectThrow(NSInvalidArgumentException, self, _cmd, "it can not be a path");
    return [room bytes];
}
@end

#pragma mark Where things are

static NSString *text(const char *text) { return text ? [NSString stringWithUTF8String:text] : nil; }

NSString *NSUserName(void) { return [(id)CFCopyUserName() autorelease]; }
NSString *NSFullUserName(void) {
    struct passwd *its = getpwuid(getuid());
    return its && its->pw_gecos ? text(its->pw_gecos) : NSUserName();
}
NSString *NSHomeDirectory(void) {
    CFURLRef home = CFCopyHomeDirectoryURLForUser(NULL);
    if (!home) return @"/";
    CFStringRef path = CFURLCopyFileSystemPath(home, kCFURLPOSIXPathStyle);
    CFRelease(home);
    return [(id)path autorelease];
}
NSString *NSHomeDirectoryForUser(NSString *name) {
    if (!name) return NSHomeDirectory();
    struct passwd *its = getpwnam([name UTF8String]);
    return its ? text(its->pw_dir) : nil;
}
NSString *NSOpenStepRootDirectory(void) { return @"/"; }
NSString *NSTemporaryDirectory(void) {
    char room[PATH_MAX];
    const char *path = getenv("TMPDIR");
    if ((!path || *path != '/') && confstr(_CS_DARWIN_USER_TEMP_DIR, room, sizeof(room)) > 0) path = room;
    if (!path || *path != '/') path = "/tmp";
    NSString *folder = text(path);
    return [folder hasSuffix:@"/"] ? folder : [folder stringByAppendingString:@"/"];
}
NSArray *NSSearchPathForDirectoriesInDomains(NSSearchPathDirectory directory, NSSearchPathDomainMask domains,
                                             BOOL expandTilde) {
    NSMutableArray *paths = [NSMutableArray array];
    char path[PATH_MAX];
    sysdir_search_path_enumeration_state state = sysdir_start_search_path_enumeration(
        (sysdir_search_path_directory_t)directory, (sysdir_search_path_domain_mask_t)domains);
    while ((state = sysdir_get_next_search_path_enumeration(state, path)))
        [paths addObject:expandTilde ? [text(path) stringByExpandingTildeInPath] : text(path)];
    return paths;
}
