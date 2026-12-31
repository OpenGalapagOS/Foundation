// SPDX-License-Identifier: Apache-2.0
// Files and folders: what there is, and making, copying, moving and removing it.
#import "files.h"
#include <copyfile.h>
#include <dirent.h>
#include <fcntl.h>
#include <grp.h>
#include <limits.h>
#include <pwd.h>
#include <sys/attr.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/stdio.h>
#include <sys/time.h>
#include <unistd.h>

#define NAMED(type, name) type const name = @ #name;
NAMED(NSFileAttributeKey, NSFileType)
NAMED(NSFileAttributeType, NSFileTypeDirectory)
NAMED(NSFileAttributeType, NSFileTypeRegular)
NAMED(NSFileAttributeType, NSFileTypeSymbolicLink)
NAMED(NSFileAttributeType, NSFileTypeSocket)
NAMED(NSFileAttributeType, NSFileTypeCharacterSpecial)
NAMED(NSFileAttributeType, NSFileTypeBlockSpecial)
NAMED(NSFileAttributeType, NSFileTypeUnknown)
NAMED(NSFileAttributeKey, NSFileSize)
NAMED(NSFileAttributeKey, NSFileModificationDate)
NAMED(NSFileAttributeKey, NSFileReferenceCount)
NAMED(NSFileAttributeKey, NSFileDeviceIdentifier)
NAMED(NSFileAttributeKey, NSFileOwnerAccountName)
NAMED(NSFileAttributeKey, NSFileGroupOwnerAccountName)
NAMED(NSFileAttributeKey, NSFilePosixPermissions)
NAMED(NSFileAttributeKey, NSFileSystemNumber)
NAMED(NSFileAttributeKey, NSFileSystemFileNumber)
NAMED(NSFileAttributeKey, NSFileExtensionHidden)
NAMED(NSFileAttributeKey, NSFileHFSCreatorCode)
NAMED(NSFileAttributeKey, NSFileHFSTypeCode)
NAMED(NSFileAttributeKey, NSFileImmutable)
NAMED(NSFileAttributeKey, NSFileAppendOnly)
NAMED(NSFileAttributeKey, NSFileCreationDate)
NAMED(NSFileAttributeKey, NSFileOwnerAccountID)
NAMED(NSFileAttributeKey, NSFileGroupOwnerAccountID)
NAMED(NSFileAttributeKey, NSFileBusy)
NAMED(NSFileAttributeKey, NSFileProtectionKey)
NAMED(NSFileProtectionType, NSFileProtectionNone)
NAMED(NSFileProtectionType, NSFileProtectionComplete)
NAMED(NSFileProtectionType, NSFileProtectionCompleteUnlessOpen)
NAMED(NSFileProtectionType, NSFileProtectionCompleteUntilFirstUserAuthentication)
NAMED(NSFileAttributeKey, NSFileSystemSize)
NAMED(NSFileAttributeKey, NSFileSystemFreeSize)
NAMED(NSFileAttributeKey, NSFileSystemNodes)
NAMED(NSFileAttributeKey, NSFileSystemFreeNodes)

static const char *file(NSString *path) { return [path length] ? [path fileSystemRepresentation] : ""; }
static NSString *text(const char *text) {
    return [(id)CFStringCreateWithFileSystemRepresentation(NULL, text) autorelease];
}
static BOOL is_folder(NSString *path) {
    struct stat its;
    return lstat(file(path), &its) == 0 && S_ISDIR(its.st_mode);
}

#pragma mark Attributes

static NSDate *date(struct timespec its) {
    return [NSDate dateWithTimeIntervalSince1970:(double)its.tv_sec + 1e-9 * (double)its.tv_nsec];
}
static NSString *type_of(mode_t mode) {
    switch (mode & S_IFMT) {
    case S_IFREG: return NSFileTypeRegular;
    case S_IFDIR: return NSFileTypeDirectory;
    case S_IFLNK: return NSFileTypeSymbolicLink;
    case S_IFSOCK: return NSFileTypeSocket;
    case S_IFCHR: return NSFileTypeCharacterSpecial;
    case S_IFBLK: return NSFileTypeBlockSpecial;
    }
    return NSFileTypeUnknown;
}
static NSDictionary *attributes_of(const char *path) {
    struct stat its;
    if (lstat(path, &its)) return nil;
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithDictionary:@{
        NSFileType : type_of(its.st_mode),
        NSFileSize : @((unsigned long long)its.st_size),
        NSFileModificationDate : date(its.st_mtimespec),
        NSFileCreationDate : date(its.st_birthtimespec),
        NSFileReferenceCount : @(its.st_nlink),
        NSFilePosixPermissions : @(its.st_mode & 07777),
        NSFileSystemNumber : @(its.st_dev),
        NSFileSystemFileNumber : @(its.st_ino),
        NSFileOwnerAccountID : @(its.st_uid),
        NSFileGroupOwnerAccountID : @(its.st_gid),
        NSFileExtensionHidden : @NO,
    }];
    struct passwd owner, *is_owner = NULL;
    struct group group, *is_group = NULL;
    char room[4096];
    if (!getpwuid_r(its.st_uid, &owner, room, sizeof(room), &is_owner) && is_owner)
        [all setObject:text(owner.pw_name) forKey:NSFileOwnerAccountName];
    if (!getgrgid_r(its.st_gid, &group, room, sizeof(room), &is_group) && is_group)
        [all setObject:text(group.gr_name) forKey:NSFileGroupOwnerAccountName];
    if (S_ISCHR(its.st_mode) || S_ISBLK(its.st_mode)) [all setObject:@(its.st_rdev) forKey:NSFileDeviceIdentifier];
    if (its.st_flags & (UF_IMMUTABLE | SF_IMMUTABLE)) [all setObject:@YES forKey:NSFileImmutable];
    if (its.st_flags & (UF_APPEND | SF_APPEND)) [all setObject:@YES forKey:NSFileAppendOnly];
    return all;
}
static int set_time(const char *path, attrgroup_t which, NSDate *when) {
    double seconds = [when timeIntervalSince1970], whole = floor(seconds);
    struct timespec its = {(time_t)whole, (long)((seconds - whole) * 1e9)};
    struct attrlist ask = {.bitmapcount = ATTR_BIT_MAP_COUNT, .commonattr = which};
    return setattrlist(path, &ask, &its, sizeof(its), 0);
}
// Sets those that can be set, and says by a number what went wrong.
static int set_attributes(const char *path, NSDictionary *all) {
    id owner = [all objectForKey:NSFileOwnerAccountID], group = [all objectForKey:NSFileGroupOwnerAccountID];
    if (!owner && [all objectForKey:NSFileOwnerAccountName]) {
        struct passwd *its = getpwnam([[all objectForKey:NSFileOwnerAccountName] UTF8String]);
        if (its) owner = @(its->pw_uid);
    }
    if (!group && [all objectForKey:NSFileGroupOwnerAccountName]) {
        struct group *its = getgrnam([[all objectForKey:NSFileGroupOwnerAccountName] UTF8String]);
        if (its) group = @(its->gr_gid);
    }
    if ((owner || group) &&
        chown(path, owner ? [owner unsignedIntValue] : (uid_t)-1, group ? [group unsignedIntValue] : (gid_t)-1))
        return errno;
    id value = [all objectForKey:NSFilePosixPermissions];
    if (value && chmod(path, [value unsignedShortValue])) return errno;
    if ((value = [all objectForKey:NSFileCreationDate]) && set_time(path, ATTR_CMN_CRTIME, value)) return errno;
    if ((value = [all objectForKey:NSFileModificationDate]) && set_time(path, ATTR_CMN_MODTIME, value)) return errno;
    // Last, since a file that may not change takes none of the others.
    id fixed = [all objectForKey:NSFileImmutable], grows = [all objectForKey:NSFileAppendOnly];
    if (fixed || grows) {
        struct stat its;
        if (stat(path, &its)) return errno;
        uint32_t flags = its.st_flags;
        if (fixed) flags = [fixed boolValue] ? flags | UF_IMMUTABLE : flags & ~(uint32_t)UF_IMMUTABLE;
        if (grows) flags = [grows boolValue] ? flags | UF_APPEND : flags & ~(uint32_t)UF_APPEND;
        if (flags != its.st_flags && chflags(path, flags)) return errno;
    }
    return 0;
}

@implementation NSDictionary (NSFileAttributes)
#define ANSWER(type, name, key, message) \
    -(type)name { \
        return [[self objectForKey:key] message]; \
    }
ANSWER(unsigned long long, fileSize, NSFileSize, unsignedLongLongValue)
ANSWER(NSDate *, fileModificationDate, NSFileModificationDate, self)
ANSWER(NSString *, fileType, NSFileType, self)
ANSWER(NSUInteger, filePosixPermissions, NSFilePosixPermissions, unsignedIntegerValue)
ANSWER(NSString *, fileOwnerAccountName, NSFileOwnerAccountName, self)
ANSWER(NSString *, fileGroupOwnerAccountName, NSFileGroupOwnerAccountName, self)
ANSWER(NSInteger, fileSystemNumber, NSFileSystemNumber, integerValue)
ANSWER(NSUInteger, fileSystemFileNumber, NSFileSystemFileNumber, unsignedIntegerValue)
ANSWER(BOOL, fileExtensionHidden, NSFileExtensionHidden, boolValue)
ANSWER(BOOL, fileIsImmutable, NSFileImmutable, boolValue)
ANSWER(BOOL, fileIsAppendOnly, NSFileAppendOnly, boolValue)
ANSWER(NSDate *, fileCreationDate, NSFileCreationDate, self)
ANSWER(NSNumber *, fileOwnerAccountID, NSFileOwnerAccountID, self)
ANSWER(NSNumber *, fileGroupOwnerAccountID, NSFileGroupOwnerAccountID, self)
@end

#pragma mark Folders

// The names in a folder, or nil with the number in `errno`.
static NSMutableArray *names_in(const char *path) {
    DIR *folder = opendir(path);
    if (!folder) return nil;
    NSMutableArray *names = [NSMutableArray array];
    for (struct dirent *one; (errno = 0, one = readdir(folder));) {
        if (!strcmp(one->d_name, ".") || !strcmp(one->d_name, "..")) continue;
        NSString *name = text(one->d_name);
        if (name) [names addObject:name];
    }
    int failed = errno;
    closedir(folder);
    errno = failed;
    return failed ? nil : names;
}

@interface NSDirectoryEnumerator ()
@end
@implementation NSDirectoryEnumerator
- (NSDictionary *)fileAttributes {
    ABSTRACT;
}
- (NSDictionary *)directoryAttributes {
    ABSTRACT;
}
- (NSUInteger)level {
    ABSTRACT;
}
- (void)skipDescendants {
    ABSTRACT;
}
- (void)skipDescendents {
    [self skipDescendants];
}
- (BOOL)isEnumeratingDirectoryPostOrder {
    return NO;
}
@end

@interface __NSFolderEnumerator : NSDirectoryEnumerator {
  @public
    NSString *_top, *_now;
    NSURL *_url;
    // For each folder that it is in, the names that are left in it, the last first, and its path below the top.
    NSMutableArray *_left, *_paths;
    NSDirectoryEnumerationOptions _options;
    BOOL (^_handler)(NSURL *, NSError *);
    BOOL _enters, _leaves, _is_over;
}
@end
@implementation __NSFolderEnumerator
- (void)dealloc {
    [_top release];
    [_now release];
    [_url release];
    [_left release];
    [_paths release];
    [_handler release];
    [super dealloc];
}
static NSString *under(NSString *folder, NSString *name) {
    return [folder length] ? [folder stringByAppendingPathComponent:name] : name;
}
- (NSURL *)_urlOf:(NSString *)path isFolder:(BOOL)folder {
    if (_options & NSDirectoryEnumerationProducesRelativePathURLs)
        return [NSURL fileURLWithPath:path isDirectory:folder relativeToURL:_url];
    return [NSURL fileURLWithPath:under(_top, path) isDirectory:folder];
}
- (BOOL)_enter:(NSString *)path {
    NSMutableArray *names = names_in(file(under(_top, path)));
    if (!names) {
        NSError *error = _NSFileError(errno, YES, under(_top, path));
        if (_handler && !_handler([self _urlOf:path isFolder:YES], error)) _is_over = YES;
        return NO;
    }
    [_left addObject:[[[[names reverseObjectEnumerator] allObjects] mutableCopy] autorelease]];
    [_paths addObject:path];
    return YES;
}
- (id)nextObject {
    if (_enters && _now) {
        _enters = NO;
        [self _enter:_now];
    }
    _leaves = NO;
    while (!_is_over && [_left count]) {
        NSMutableArray *names = [_left lastObject];
        if (![names count]) {
            NSString *done = [[[_paths lastObject] retain] autorelease];
            [_left removeLastObject];
            [_paths removeLastObject];
            if (!(_options & NSDirectoryEnumerationIncludesDirectoriesPostOrder) || ![done length]) continue;
            [_now release];
            _now = [done copy];
            _leaves = YES;
            return _url ? (id)[self _urlOf:done isFolder:YES] : done;
        }
        NSString *path = under([_paths lastObject], [names lastObject]);
        [names removeLastObject];
        BOOL folder = is_folder(under(_top, path));
        NSURL *url = _url ? [self _urlOf:path isFolder:folder] : nil;
        id value = nil;
        if (_options & NSDirectoryEnumerationSkipsHiddenFiles) {
            [url getResourceValue:&value forKey:NSURLIsHiddenKey error:NULL];
            if ([value boolValue]) continue;
        }
        _enters = folder && !(_options & NSDirectoryEnumerationSkipsSubdirectoryDescendants);
        if (_enters && (_options & NSDirectoryEnumerationSkipsPackageDescendants)) {
            [url getResourceValue:&value forKey:NSURLIsPackageKey error:NULL];
            _enters = ![value boolValue];
        }
        [_now release];
        _now = [path copy];
        return url ? (id)url : _now;
    }
    [_now release];
    _now = nil;
    return nil;
}
- (NSDictionary *)fileAttributes {
    return _now ? attributes_of(file(under(_top, _now))) : nil;
}
- (NSDictionary *)directoryAttributes {
    return attributes_of(file(_top));
}
- (NSUInteger)level {
    return [_left count];
}
- (void)skipDescendants {
    _enters = NO;
}
- (BOOL)isEnumeratingDirectoryPostOrder {
    return _leaves;
}
@end

#pragma mark Copying, moving, linking and removing

@interface NSFileManager () {
    id<NSFileManagerDelegate> _delegate;
}
@end

// What a manager does to an item and what is in it. Its delegate is asked before each.
struct work {
    NSFileManager *manager;
    id delegate;
    BOOL urls; // Whether the program gave URLs, so that the delegate is asked with them.
    SEL may, may_url, goes_on, goes_on_url;
    NSError *error;
};
static NSURL *url_of(NSString *path) { return [NSURL fileURLWithPath:path]; }

static BOOL may(struct work *work, NSString *from, NSString *to) {
    id delegate = work->delegate;
    if (work->urls && [delegate respondsToSelector:work->may_url])
        return to ? ((BOOL(*)(id, SEL, id, id, id))[delegate methodForSelector:work->may_url])(
                        delegate, work->may_url, work->manager, url_of(from), url_of(to))
                  : ((BOOL(*)(id, SEL, id, id))[delegate methodForSelector:work->may_url])(delegate, work->may_url,
                                                                                           work->manager, url_of(from));
    if (![delegate respondsToSelector:work->may]) return YES;
    return to ? ((BOOL(*)(id, SEL, id, id, id))[delegate methodForSelector:work->may])(delegate, work->may,
                                                                                       work->manager, from, to)
              : ((BOOL(*)(id, SEL, id, id))[delegate methodForSelector:work->may])(delegate, work->may, work->manager,
                                                                                   from);
}
// Something went wrong. Whether to go on is the delegate's to say.
static BOOL goes_on(struct work *work, int number, NSString *from, NSString *to) {
    id delegate = work->delegate;
    NSError *error = to ? _NSFileErrorBetween(number, from, to) : _NSFileError(number, NO, from);
    BOOL goes = NO;
    if (work->urls && [delegate respondsToSelector:work->goes_on_url]) {
        IMP ask = [delegate methodForSelector:work->goes_on_url];
        goes =
            to ? ((BOOL(*)(id, SEL, id, id, id, id))ask)(delegate, work->goes_on_url, work->manager, error,
                                                         url_of(from), url_of(to))
               : ((BOOL(*)(id, SEL, id, id, id))ask)(delegate, work->goes_on_url, work->manager, error, url_of(from));
    } else if ([delegate respondsToSelector:work->goes_on]) {
        IMP ask = [delegate methodForSelector:work->goes_on];
        goes = to ? ((BOOL(*)(id, SEL, id, id, id, id))ask)(delegate, work->goes_on, work->manager, error, from, to)
                  : ((BOOL(*)(id, SEL, id, id, id))ask)(delegate, work->goes_on, work->manager, error, from);
    }
    if (!goes) work->error = error;
    return goes;
}

static BOOL discard(struct work *work, NSString *path) {
    if (!may(work, path, nil)) return YES;
    struct stat its;
    if (lstat(file(path), &its)) return goes_on(work, errno, path, nil);
    if (!S_ISDIR(its.st_mode)) return !unlink(file(path)) || goes_on(work, errno, path, nil);
    if (!rmdir(file(path))) return YES;
    if (errno != ENOTEMPTY && errno != EEXIST) return goes_on(work, errno, path, nil);
    @autoreleasepool {
        NSArray *names = names_in(file(path));
        if (!names && !goes_on(work, errno, path, nil)) {
            [work->error retain];
        } else {
            for (NSString *name in names) {
                if (discard(work, [path stringByAppendingPathComponent:name])) continue;
                [work->error retain];
                break;
            }
        }
    }
    [work->error autorelease];
    if (work->error) return NO;
    if (!rmdir(file(path))) return YES;
    // What the delegate said to leave keeps its folder.
    return errno == ENOTEMPTY || errno == EEXIST || goes_on(work, errno, path, nil);
}

// Copies or links an item, and for a folder what is in it.
static BOOL duplicate(struct work *work, NSString *from, NSString *to, BOOL links) {
    if (!may(work, from, to)) return YES;
    struct stat its;
    if (lstat(file(from), &its)) return goes_on(work, errno, from, to);
    if (!S_ISDIR(its.st_mode)) {
        if (links && !link(file(from), file(to))) return YES;
        if (!links && !copyfile(file(from), file(to), NULL, COPYFILE_CLONE)) return YES;
        return goes_on(work, errno, from, to);
    }
    // The copy may not allow writing into it, so it does that only at the end.
    BOOL made = !mkdir(file(to), (its.st_mode & 07777) | 0700);
    if (!made && !goes_on(work, errno, from, to)) return NO;
    @autoreleasepool {
        NSArray *names = names_in(file(from));
        if (!names && !goes_on(work, errno, from, to)) [work->error retain];
        for (NSString *name in work->error ? nil : names) {
            if (duplicate(work, [from stringByAppendingPathComponent:name], [to stringByAppendingPathComponent:name],
                          links))
                continue;
            [work->error retain];
            break;
        }
    }
    [work->error autorelease];
    if (work->error) return NO;
    copyfile_flags_t what = COPYFILE_SECURITY | COPYFILE_XATTR | COPYFILE_NOFOLLOW;
    if (made && copyfile(file(from), file(to), NULL, what) && errno != ENOTSUP && !goes_on(work, errno, from, to))
        return NO;
    return YES;
}
// Whether a folder is, or is around, where something goes.
static BOOL is_within(NSString *folder, NSString *path) {
    char its[PATH_MAX], other[PATH_MAX];
    NSString *around = [path stringByDeletingLastPathComponent];
    if (!is_folder(folder) || !realpath(file(folder), its) || !realpath([around length] ? file(around) : ".", other))
        return NO;
    size_t length = strlen(its);
    return !strncmp(its, other, length) && (!other[length] || other[length] == '/');
}
static BOOL copy_or_link(struct work *work, NSString *from, NSString *to, BOOL links) {
    if (is_within(from, to)) return goes_on(work, EINVAL, from, to);
    return duplicate(work, from, to, links);
}
static BOOL move(struct work *work, NSString *from, NSString *to) {
    if (!may(work, from, to)) return YES;
    struct stat its, there;
    if (lstat(file(from), &its)) return goes_on(work, errno, from, to);
    // The same file under another name is only that where a name in capitals is no other name.
    if (!lstat(file(to), &there) && (its.st_ino != there.st_ino || its.st_dev != there.st_dev))
        return goes_on(work, EEXIST, from, to);
    if (!renamex_np(file(from), file(to), RENAME_EXCL)) return YES;
    if ((errno == ENOTSUP || errno == EINVAL || errno == EEXIST) && !rename(file(from), file(to))) return YES;
    if (errno != EXDEV) return goes_on(work, errno, from, to);
    // To another volume. The delegate has said yes to all of it.
    struct work quiet = {.manager = work->manager};
    if (duplicate(&quiet, from, to, NO) && discard(&quiet, from)) return YES;
    work->error = quiet.error;
    return NO;
}

#define WORK(does, doing, by_url) \
    { \
        .manager = self, .delegate = _delegate, .urls = by_url, \
        .may = @selector(fileManager:should##does##ItemAtPath:toPath:), \
        .may_url = @selector(fileManager:should##does##ItemAtURL:toURL:), \
        .goes_on = @selector(fileManager:shouldProceedAfterError:doing##ItemAtPath:toPath:), \
        .goes_on_url = @selector(fileManager:shouldProceedAfterError:doing##ItemAtURL:toURL:), \
    }
#define BOTH_WAYS(name, does, doing, expression) \
    -(BOOL)name##ItemAtPath : (NSString *)from toPath : (NSString *)to error : (NSError **)error { \
        CHECK(from &&to, "there is no path"); \
        struct work work = WORK(does, doing, NO); \
        if (expression) return YES; \
        FAIL(error, work.error); \
    } \
    -(BOOL)name##ItemAtURL : (NSURL *)a toURL : (NSURL *)b error : (NSError **)error { \
        NSString *from = _NSFilePath(a, NO, error), *to = from ? _NSFilePath(b, NO, error) : nil; \
        if (!to) return NO; \
        struct work work = WORK(does, doing, YES); \
        if (expression) return YES; \
        FAIL(error, work.error); \
    }

@implementation NSFileManager
+ (NSFileManager *)defaultManager {
    static NSFileManager *manager;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ manager = [NSFileManager new]; });
    return manager;
}
- (id<NSFileManagerDelegate>)delegate {
    return _delegate;
}
- (void)setDelegate:(id<NSFileManagerDelegate>)delegate {
    _delegate = delegate;
}

// clang-format off
BOTH_WAYS(copy, Copy, copying, copy_or_link(&work, from, to, NO))
BOTH_WAYS(link, Link, linking, copy_or_link(&work, from, to, YES))
BOTH_WAYS(move, Move, moving, move(&work, from, to))
// clang-format on

- (BOOL)_remove:(NSString *)path urls:(BOOL)urls error:(NSError **)error {
    struct work work = {
        .manager = self,
        .delegate = _delegate,
        .urls = urls,
        .may = @selector(fileManager:shouldRemoveItemAtPath:),
        .may_url = @selector(fileManager:shouldRemoveItemAtURL:),
        .goes_on = @selector(fileManager:shouldProceedAfterError:removingItemAtPath:),
        .goes_on_url = @selector(fileManager:shouldProceedAfterError:removingItemAtURL:),
    };
    if (discard(&work, path)) return YES;
    FAIL(error, work.error);
}
- (BOOL)removeItemAtPath:(NSString *)path error:(NSError **)error {
    CHECK(path, "there is no path");
    return [self _remove:path urls:NO error:error];
}
- (BOOL)removeItemAtURL:(NSURL *)url error:(NSError **)error {
    NSString *path = _NSFilePath(url, NO, error);
    return path && [self _remove:path urls:YES error:error];
}
- (BOOL)trashItemAtURL:(NSURL *)url resultingItemURL:(NSURL **)result error:(NSError **)error {
    NSString *path = _NSFilePath(url, NO, error);
    if (!path) return NO;
    NSString *trash = [NSHomeDirectory() stringByAppendingPathComponent:@".Trash"];
    if (mkdir(file(trash), 0700) && errno != EEXIST) FAIL(error, _NSFileError(errno, NO, trash));
    NSString *name = [path lastPathComponent], *bare = [name stringByDeletingPathExtension],
             *extension = [name pathExtension];
    for (int number = 1;; number++) {
        NSString *to = [trash stringByAppendingPathComponent:name];
        if (![self _exists:to]) {
            struct work work = {.manager = self};
            if (!move(&work, path, to)) FAIL(error, work.error);
            if (result) *result = [NSURL fileURLWithPath:to];
            return YES;
        }
        name = [NSString stringWithFormat:@"%@ %d", bare, number + 1];
        if ([extension length]) name = [name stringByAppendingPathExtension:extension];
    }
}
- (BOOL)_exists:(NSString *)path {
    struct stat its;
    return lstat(file(path), &its) == 0;
}

#pragma mark Making

- (BOOL)createDirectoryAtPath:(NSString *)path
    withIntermediateDirectories:(BOOL)intermediates
                     attributes:(NSDictionary *)attributes
                          error:(NSError **)error {
    CHECK(path, "there is no path");
    if (mkdir(file(path), 0777)) {
        struct stat its;
        int failed = errno;
        if (failed == EEXIST && intermediates && !stat(file(path), &its) && S_ISDIR(its.st_mode)) return YES;
        NSString *around = [path stringByDeletingLastPathComponent];
        if (failed != ENOENT || !intermediates || ![around length] || [around isEqualToString:path])
            FAIL(error, _NSFileError(failed, NO, path));
        if (![self createDirectoryAtPath:around withIntermediateDirectories:YES attributes:attributes error:error])
            return NO;
        // Another may have made it meanwhile.
        if (mkdir(file(path), 0777) && errno != EEXIST) FAIL(error, _NSFileError(errno, NO, path));
    }
    int failed = attributes ? set_attributes(file(path), attributes) : 0;
    if (failed) FAIL(error, _NSFileError(failed, NO, path));
    return YES;
}
- (BOOL)createDirectoryAtURL:(NSURL *)url
    withIntermediateDirectories:(BOOL)intermediates
                     attributes:(NSDictionary *)attributes
                          error:(NSError **)error {
    NSString *path = _NSFilePath(url, NO, error);
    return path && [self createDirectoryAtPath:path
                       withIntermediateDirectories:intermediates
                                        attributes:attributes
                                             error:error];
}
- (BOOL)createFileAtPath:(NSString *)path contents:(NSData *)data attributes:(NSDictionary *)attributes {
    if (![path length]) return NO;
    if (!_NSFileWrite(path, data ? data : [NSData data], 0, NULL)) return NO;
    return !attributes || !set_attributes(file(path), attributes);
}
- (BOOL)createSymbolicLinkAtPath:(NSString *)path withDestinationPath:(NSString *)destination error:(NSError **)error {
    CHECK(path && destination, "there is no path");
    if (!symlink(file(destination), file(path))) return YES;
    FAIL(error, _NSFileError(errno, NO, path));
}
- (BOOL)createSymbolicLinkAtURL:(NSURL *)url withDestinationURL:(NSURL *)destination error:(NSError **)error {
    NSString *path = _NSFilePath(url, NO, error);
    // A URL that is relative to another leads there from the link itself.
    NSString *to = path && _NSFilePath(destination, NO, error)
                       ? [destination baseURL] ? [destination relativePath] : [destination path]
                       : nil;
    return to && [self createSymbolicLinkAtPath:path withDestinationPath:to error:error];
}
- (NSString *)destinationOfSymbolicLinkAtPath:(NSString *)path error:(NSError **)error {
    CHECK(path, "there is no path");
    char to[PATH_MAX];
    ssize_t length = readlink(file(path), to, sizeof(to) - 1);
    if (length < 0) FAIL(error, _NSFileError(errno, YES, path));
    to[length] = 0;
    return text(to);
}
- (BOOL)setAttributes:(NSDictionary *)attributes ofItemAtPath:(NSString *)path error:(NSError **)error {
    CHECK(path, "there is no path");
    int failed = access(file(path), F_OK) ? errno : set_attributes(file(path), attributes);
    if (failed) FAIL(error, _NSFileError(failed, NO, path));
    return YES;
}
- (BOOL)replaceItemAtURL:(NSURL *)url
           withItemAtURL:(NSURL *)other
          backupItemName:(NSString *)backup
                 options:(NSFileManagerItemReplacementOptions)options
        resultingItemURL:(NSURL **)result
                   error:(NSError **)error {
    NSString *path = _NSFilePath(url, NO, error), *from = path ? _NSFilePath(other, NO, error) : nil;
    if (!from) return NO;
    struct work work = {.manager = self};
    NSString *folder = [path stringByDeletingLastPathComponent], *aside = nil;
    if (![self _exists:from]) FAIL(error, _NSFileErrorBetween(ENOENT, from, path));
    if ([self _exists:path]) {
        if (!(options & NSFileManagerItemReplacementUsingNewMetadataOnly)) {
            struct stat its;
            if (!stat(file(path), &its)) chmod(file(from), its.st_mode & 07777);
            if (!stat(file(path), &its)) set_time(file(from), ATTR_CMN_CRTIME, date(its.st_birthtimespec));
        }
        if (!backup) backup = [NSString stringWithFormat:@".%@.%08x", [path lastPathComponent], arc4random()];
        aside = [folder stringByAppendingPathComponent:backup];
        if ([self _exists:aside] && !discard(&work, aside)) FAIL(error, work.error);
        if (!move(&work, path, aside)) FAIL(error, work.error);
    }
    if (!move(&work, from, path)) {
        if (aside) rename(file(aside), file(path));
        FAIL(error, work.error);
    }
    if (aside && !(options & NSFileManagerItemReplacementWithoutDeletingBackupItem)) {
        struct work clean = {.manager = self};
        discard(&clean, aside);
    }
    if (result) *result = [NSURL fileURLWithPath:path];
    return YES;
}

#pragma mark Looking

- (NSArray *)contentsOfDirectoryAtPath:(NSString *)path error:(NSError **)error {
    CHECK(path, "there is no path");
    NSArray *names = names_in(file(path));
    if (!names) FAIL(error, _NSFileError(errno, YES, path));
    return names;
}
- (NSArray *)contentsOfDirectoryAtURL:(NSURL *)url
           includingPropertiesForKeys:(NSArray *)keys
                              options:(NSDirectoryEnumerationOptions)options
                                error:(NSError **)error {
    __block NSError *failed = nil;
    NSString *path = _NSFilePath(url, YES, error);
    if (!path) return nil;
    options |= NSDirectoryEnumerationSkipsSubdirectoryDescendants;
    NSArray *all = [[self enumeratorAtURL:url
               includingPropertiesForKeys:keys
                                  options:options & ~(NSUInteger)NSDirectoryEnumerationIncludesDirectoriesPostOrder
                             errorHandler:^BOOL(NSURL *its, NSError *error) {
                                 failed = error;
                                 return NO;
                             }] allObjects];
    if (failed) FAIL(error, failed);
    return all;
}
- (NSArray *)subpathsOfDirectoryAtPath:(NSString *)path error:(NSError **)error {
    CHECK(path, "there is no path");
    if (!names_in(file(path))) FAIL(error, _NSFileError(errno, YES, path));
    return [[self enumeratorAtPath:path] allObjects];
}
- (NSArray *)subpathsAtPath:(NSString *)path {
    return path ? [self subpathsOfDirectoryAtPath:path error:NULL] : nil;
}
- (NSDirectoryEnumerator *)enumeratorAtPath:(NSString *)path {
    if (!path || !names_in(file(path))) return nil;
    return [self _enumerator:path url:nil options:0 handler:nil];
}
- (NSDirectoryEnumerator *)enumeratorAtURL:(NSURL *)url
                includingPropertiesForKeys:(NSArray *)keys
                                   options:(NSDirectoryEnumerationOptions)options
                              errorHandler:(BOOL (^)(NSURL *, NSError *))handler {
    NSString *path = _NSFilePath(url, YES, NULL);
    return path ? [self _enumerator:path url:url options:options handler:handler] : nil;
}
- (NSDirectoryEnumerator *)_enumerator:(NSString *)path
                                   url:(NSURL *)url
                               options:(NSDirectoryEnumerationOptions)options
                               handler:(BOOL (^)(NSURL *, NSError *))handler {
    __NSFolderEnumerator *one = [[__NSFolderEnumerator new] autorelease];
    one->_top = [path copy];
    one->_url = [url copy];
    one->_options = options;
    one->_handler = [handler copy];
    one->_left = [NSMutableArray new];
    one->_paths = [NSMutableArray new];
    [one _enter:@""];
    return one;
}
- (NSDictionary *)attributesOfItemAtPath:(NSString *)path error:(NSError **)error {
    CHECK(path, "there is no path");
    NSDictionary *all = attributes_of(file(path));
    if (!all) FAIL(error, _NSFileError(errno, YES, path));
    return all;
}
- (NSDictionary *)attributesOfFileSystemForPath:(NSString *)path error:(NSError **)error {
    CHECK(path, "there is no path");
    struct statfs its;
    struct stat item;
    if (statfs(file(path), &its) || stat(file(path), &item)) FAIL(error, _NSFileError(errno, YES, path));
    return @{
        NSFileSystemSize : @((unsigned long long)its.f_blocks * its.f_bsize),
        NSFileSystemFreeSize : @((unsigned long long)its.f_bavail * its.f_bsize),
        NSFileSystemNodes : @(its.f_files),
        NSFileSystemFreeNodes : @(its.f_ffree),
        NSFileSystemNumber : @(item.st_dev),
    };
}
- (BOOL)fileExistsAtPath:(NSString *)path isDirectory:(BOOL *)folder {
    struct stat its;
    if (!path || stat(file(path), &its)) return NO;
    if (folder) *folder = S_ISDIR(its.st_mode);
    return YES;
}
- (BOOL)fileExistsAtPath:(NSString *)path {
    return [self fileExistsAtPath:path isDirectory:NULL];
}
- (BOOL)isReadableFileAtPath:(NSString *)path {
    return path && !access(file(path), R_OK);
}
- (BOOL)isWritableFileAtPath:(NSString *)path {
    return path && !access(file(path), W_OK);
}
- (BOOL)isExecutableFileAtPath:(NSString *)path {
    return path && !access(file(path), X_OK);
}
- (BOOL)isDeletableFileAtPath:(NSString *)path {
    struct stat its, around;
    if (!path || lstat(file(path), &its)) return NO;
    NSString *folder = [path stringByDeletingLastPathComponent];
    const char *in = [folder length] ? file(folder) : ".";
    if (access(in, W_OK | X_OK) || stat(in, &around) || its.st_flags & (UF_IMMUTABLE | SF_IMMUTABLE)) return NO;
    // In a folder such as /tmp one may take away only one's own.
    uid_t own = geteuid();
    return !(around.st_mode & S_ISVTX) || !own || own == its.st_uid || own == around.st_uid;
}
- (NSData *)contentsAtPath:(NSString *)path {
    return path ? [_NSFileRead(path, 0, NULL) autorelease] : nil;
}
- (BOOL)contentsEqualAtPath:(NSString *)path andPath:(NSString *)other {
    struct stat one, two;
    if (!path || !other || lstat(file(path), &one) || lstat(file(other), &two)) return NO;
    if (one.st_ino == two.st_ino && one.st_dev == two.st_dev) return YES;
    if ((one.st_mode & S_IFMT) != (two.st_mode & S_IFMT)) return NO;
    if (S_ISLNK(one.st_mode))
        return [[self destinationOfSymbolicLinkAtPath:path error:NULL]
            isEqual:[self destinationOfSymbolicLinkAtPath:other error:NULL]];
    if (S_ISREG(one.st_mode))
        return one.st_size == two.st_size && [[self contentsAtPath:path] isEqual:[self contentsAtPath:other]];
    if (!S_ISDIR(one.st_mode)) return one.st_rdev == two.st_rdev;
    NSArray *names = names_in(file(path));
    if (!names || ![[NSSet setWithArray:names] isEqual:[NSSet setWithArray:names_in(file(other))]]) return NO;
    for (NSString *name in names)
        if (![self contentsEqualAtPath:[path stringByAppendingPathComponent:name]
                               andPath:[other stringByAppendingPathComponent:name]])
            return NO;
    return YES;
}
- (NSString *)displayNameAtPath:(NSString *)path {
    id name = nil;
    [[NSURL fileURLWithPath:path] getResourceValue:&name forKey:NSURLLocalizedNameKey error:NULL];
    return name ? name : [path lastPathComponent];
}
- (NSArray *)componentsToDisplayForPath:(NSString *)path {
    if (![self fileExistsAtPath:path]) return nil;
    NSMutableArray *names = [NSMutableArray array];
    NSString *so_far = @"";
    for (NSString *one in [path pathComponents]) {
        so_far = [so_far stringByAppendingPathComponent:one];
        [names addObject:[self displayNameAtPath:so_far]];
    }
    return names;
}
- (NSString *)currentDirectoryPath {
    char path[PATH_MAX];
    return getcwd(path, sizeof(path)) ? text(path) : @"";
}
- (BOOL)changeCurrentDirectoryPath:(NSString *)path {
    return path && !chdir(file(path));
}
- (const char *)fileSystemRepresentationWithPath:(NSString *)path {
    return [path fileSystemRepresentation];
}
- (NSString *)stringWithFileSystemRepresentation:(const char *)text length:(NSUInteger)length {
    return [[[NSString alloc] initWithBytes:text length:length encoding:NSUTF8StringEncoding] autorelease];
}

#pragma mark Where things are

- (NSArray *)mountedVolumeURLsIncludingResourceValuesForKeys:(NSArray *)keys
                                                     options:(NSVolumeEnumerationOptions)options {
    struct statfs *all;
    int count = getmntinfo(&all, MNT_NOWAIT);
    if (count <= 0) return nil;
    NSMutableArray *urls = [NSMutableArray array];
    for (int one = 0; one < count; one++)
        if (!(options & NSVolumeEnumerationSkipHiddenVolumes) || !(all[one].f_flags & MNT_DONTBROWSE))
            [urls addObject:[NSURL fileURLWithPath:text(all[one].f_mntonname) isDirectory:YES]];
    return urls;
}
- (NSArray *)URLsForDirectory:(NSSearchPathDirectory)directory inDomains:(NSSearchPathDomainMask)domains {
    NSMutableArray *urls = [NSMutableArray array];
    for (NSString *path in NSSearchPathForDirectoriesInDomains(directory, domains, YES))
        [urls addObject:[NSURL fileURLWithPath:path isDirectory:YES]];
    return urls;
}
- (NSURL *)URLForDirectory:(NSSearchPathDirectory)directory
                  inDomain:(NSSearchPathDomainMask)domain
         appropriateForURL:(NSURL *)url
                    create:(BOOL)create
                     error:(NSError **)error {
    if (directory == NSItemReplacementDirectory) {
        // A new folder on the same volume as the item, so that what is made there can take its place in one step.
        NSString *path = _NSFilePath(url, NO, error), *folder = NSTemporaryDirectory();
        struct stat its, there;
        if (!path) return nil;
        NSString *around = is_folder(path) ? path : [path stringByDeletingLastPathComponent];
        if (stat(file(around), &its)) FAIL(error, _NSFileError(errno, NO, path));
        if (stat(file(folder), &there) || its.st_dev != there.st_dev) folder = around;
        char name[PATH_MAX];
        snprintf(name, sizeof(name), "%s/.TemporaryItems-XXXXXXXX", file(folder));
        if (!mkdtemp(name)) FAIL(error, _NSFileError(errno, NO, folder));
        return [NSURL fileURLWithPath:text(name) isDirectory:YES];
    }
    CHECK(domain && !(domain & (domain - 1)), "there is no one domain");
    NSURL *found = [[self URLsForDirectory:directory inDomains:domain] firstObject];
    if (!found) FAIL(error, _NSFileError(ENOENT, YES, nil));
    if (create && ![self createDirectoryAtURL:found
                      withIntermediateDirectories:YES
                                       attributes:@{NSFilePosixPermissions : @0700}
                                            error:error])
        return nil;
    return found;
}
- (BOOL)getRelationship:(NSURLRelationship *)relationship
       ofDirectoryAtURL:(NSURL *)folder
            toItemAtURL:(NSURL *)other
                  error:(NSError **)error {
    NSString *path = _NSFilePath(folder, YES, error), *to = path ? _NSFilePath(other, YES, error) : nil;
    struct stat its, there;
    if (!to) return NO;
    if (stat(file(path), &its)) FAIL(error, _NSFileError(errno, YES, path));
    if (stat(file(to), &there)) FAIL(error, _NSFileError(errno, YES, to));
    *relationship = its.st_ino == there.st_ino && its.st_dev == there.st_dev ? NSURLRelationshipSame
                    : is_within(path, to)                                    ? NSURLRelationshipContains
                                                                             : NSURLRelationshipOther;
    return YES;
}
- (BOOL)getRelationship:(NSURLRelationship *)relationship
            ofDirectory:(NSSearchPathDirectory)directory
               inDomain:(NSSearchPathDomainMask)domain
            toItemAtURL:(NSURL *)url
                  error:(NSError **)error {
    NSURL *folder = [self URLForDirectory:directory inDomain:domain appropriateForURL:url create:NO error:error];
    return folder && [self getRelationship:relationship ofDirectoryAtURL:folder toItemAtURL:url error:error];
}
// There is no iCloud.
- (BOOL)isUbiquitousItemAtURL:(NSURL *)url {
    return NO;
}
- (NSURL *)URLForUbiquityContainerIdentifier:(NSString *)identifier {
    return nil;
}
- (id<NSObject, NSCopying>)ubiquityIdentityToken {
    return nil;
}
- (NSURL *)containerURLForSecurityApplicationGroupIdentifier:(NSString *)identifier {
    if (![identifier length] || [identifier rangeOfString:@"/"].length) return nil;
    NSString *path = [@"~/Library/Group Containers" stringByExpandingTildeInPath];
    return [NSURL fileURLWithPath:[path stringByAppendingPathComponent:identifier] isDirectory:YES];
}
@end

@implementation NSFileManager (NSUserInformation)
- (NSURL *)homeDirectoryForCurrentUser {
    return [NSURL fileURLWithPath:NSHomeDirectory() isDirectory:YES];
}
- (NSURL *)temporaryDirectory {
    return [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
}
- (NSURL *)homeDirectoryForUser:(NSString *)name {
    NSString *path = name ? NSHomeDirectoryForUser(name) : nil;
    return path ? [NSURL fileURLWithPath:path isDirectory:YES] : nil;
}
@end
