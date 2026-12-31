// SPDX-License-Identifier: Apache-2.0
// Data, strings and collections from files and into them.
#import "files.h"
#include <fcntl.h>
#include <limits.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>

#pragma mark Errors

// CoreFoundation knows the code for each number.
extern CFErrorRef _CFFileErrorCreate(int number, bool reads, CFDictionaryRef more);

NSError *_NSFileError(int number, BOOL reads, NSString *path) {
    NSDictionary *info = path ? @{NSFilePathErrorKey: path} : nil;
    return [(id)_CFFileErrorCreate(number, reads, (CFDictionaryRef)info) autorelease];
}
NSError *_NSFileErrorBetween(int number, NSString *path, NSString *other) {
    NSDictionary *info = @{
        NSFilePathErrorKey: number == EEXIST ? other : path,
        @"NSSourceFilePathErrorKey": path,
        @"NSDestinationFilePath": other,
    };
    return [(id)_CFFileErrorCreate(number, NO, (CFDictionaryRef)info) autorelease];
}
NSString *_NSFilePath(NSURL *url, BOOL reads, NSError **error) {
    NSString *path = [url isFileURL] ? [url path] : nil;
    if (path) return path;
    NSInteger code = reads ? NSFileReadUnsupportedSchemeError : NSFileWriteUnsupportedSchemeError;
    NSDictionary *info = url ? @{NSURLErrorKey: url} : nil;
    FAIL(error, [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:info]);
}

#pragma mark Bytes

NSData *_NSFileRead(NSString *path, NSDataReadingOptions options, NSError **error) {
    int file = open([path fileSystemRepresentation], O_RDONLY | O_CLOEXEC);
    if (file < 0) FAIL(error, _NSFileError(errno, YES, path));
    struct stat its;
    int failed = fstat(file, &its) ? errno : S_ISDIR(its.st_mode) ? EISDIR : 0;
    size_t length = 0, room = S_ISREG(its.st_mode) && its.st_size > 0 ? (size_t)its.st_size : 0;
    if (!failed && room && (options & NSDataReadingMappedAlways)) {
        void *bytes = mmap(NULL, room, PROT_READ, MAP_PRIVATE, file, 0);
        if (bytes != MAP_FAILED) {
            close(file);
            return [[NSData alloc] initWithBytesNoCopy:bytes
                                                length:room
                                           deallocator:^(void *its, NSUInteger length) { munmap(its, length); }];
        }
    }
    // One byte more shows the end without another step. A file may also be longer than it says, as in /dev.
    char *bytes = failed ? NULL : malloc(++room);
    while (!failed) {
        ssize_t more = read(file, bytes + length, MIN(room - length, INT_MAX));
        if (more < 0 && errno != EINTR) failed = errno;
        if (more == 0) break;
        if (more > 0) length += (size_t)more;
        if (length == room) bytes = realloc(bytes, room = room < 4096 ? 4096 : 2 * room);
    }
    close(file);
    if (!failed) return [[NSData alloc] initWithBytesNoCopy:realloc(bytes, length ? length : 1) length:length];
    free(bytes);
    FAIL(error, _NSFileError(failed, YES, path));
}

static int put(int file, NSData *data) {
    __block int failed = 0;
    [data enumerateByteRangesUsingBlock:^(const void *bytes, NSRange range, BOOL *stop) {
        for (size_t at = 0; at < range.length && !failed;) {
            ssize_t more = write(file, (const char *)bytes + at, MIN(range.length - at, INT_MAX));
            if (more < 0 && errno != EINTR) failed = errno;
            if (more > 0) at += (size_t)more;
        }
        *stop = failed != 0;
    }];
    return failed;
}
BOOL _NSFileWrite(NSString *path, NSData *data, NSDataWritingOptions options, NSError **error) {
    const char *name = [path fileSystemRepresentation];
    char target[PATH_MAX], beside[PATH_MAX + 20];
    struct stat its;
    BOOL atomic = (options & NSDataWritingAtomic) && !(options & NSDataWritingWithoutOverwriting), exists = NO;
    if (atomic && lstat(name, &its) == 0) {
        // A link stays, and the file that it leads to is written. What is no file, such as /dev/null, is written to.
        if (S_ISLNK(its.st_mode)) atomic = realpath(name, target) && stat(name = target, &its) == 0;
        exists = atomic = atomic && S_ISREG(its.st_mode);
    }
    int file = -1, failed = 0;
    if (atomic) {
        for (int once = 0; once < 100 && file < 0; once++) {
            snprintf(beside, sizeof(beside), "%s.sb-%08x", name, arc4random());
            file = open(beside, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0666);
            if (file < 0 && errno != EEXIST) break;
        }
        if (file < 0 && errno == ENAMETOOLONG) atomic = NO;
    }
    if (!atomic)
        file = open(name, O_WRONLY | O_CREAT | O_CLOEXEC |
                              (options & NSDataWritingWithoutOverwriting ? O_EXCL : O_TRUNC), 0666);
    if (file < 0) FAIL(error, _NSFileError(errno, NO, path));
    failed = put(file, data);
    if (atomic && exists && !failed) fchmod(file, its.st_mode & 07777);
    if (close(file) && !failed) failed = errno;
    if (atomic && !failed && rename(beside, name)) failed = errno;
    if (atomic && failed) unlink(beside);
    if (failed) FAIL(error, _NSFileError(failed, NO, path));
    return YES;
}

@implementation NSData (NSDataFiles)
- (instancetype)initWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)options error:(NSError **)error {
    CHECK(path, "there is no path");
    NSData *data = _NSFileRead(path, options, error);
    if (data) return [self initWithData:[data autorelease]];
    [self release];
    return nil;
}
- (instancetype)initWithContentsOfURL:(NSURL *)url options:(NSDataReadingOptions)options error:(NSError **)error {
    NSString *path = _NSFilePath(url, YES, error);
    if (path) return [self initWithContentsOfFile:path options:options error:error];
    [self release];
    return nil;
}
- (instancetype)initWithContentsOfFile:(NSString *)path {
    if (path) return [self initWithContentsOfFile:path options:0 error:NULL];
    [self release];
    return nil;
}
- (instancetype)initWithContentsOfURL:(NSURL *)url {
    return [self initWithContentsOfURL:url options:0 error:NULL];
}
+ (instancetype)dataWithContentsOfFile:(NSString *)path options:(NSDataReadingOptions)options error:(NSError **)error {
    return [[[self alloc] initWithContentsOfFile:path options:options error:error] autorelease];
}
+ (instancetype)dataWithContentsOfURL:(NSURL *)url options:(NSDataReadingOptions)options error:(NSError **)error {
    return [[[self alloc] initWithContentsOfURL:url options:options error:error] autorelease];
}
+ (instancetype)dataWithContentsOfFile:(NSString *)path {
    return [[[self alloc] initWithContentsOfFile:path] autorelease];
}
+ (instancetype)dataWithContentsOfURL:(NSURL *)url {
    return [[[self alloc] initWithContentsOfURL:url] autorelease];
}
- (BOOL)writeToFile:(NSString *)path options:(NSDataWritingOptions)options error:(NSError **)error {
    CHECK(path, "there is no path");
    return _NSFileWrite(path, self, options, error);
}
- (BOOL)writeToURL:(NSURL *)url options:(NSDataWritingOptions)options error:(NSError **)error {
    NSString *path = _NSFilePath(url, NO, error);
    return path && _NSFileWrite(path, self, options, error);
}
- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)atomically {
    return path && _NSFileWrite(path, self, atomically ? NSDataWritingAtomic : 0, NULL);
}
- (BOOL)writeToURL:(NSURL *)url atomically:(BOOL)atomically {
    return [self writeToURL:url options:atomically ? NSDataWritingAtomic : 0 error:NULL];
}
@end

#pragma mark Text

// The file says its encoding here, as `name;number`, where someone wrote it down.
static const char encoding_key[] = "com.apple.TextEncoding";
static NSStringEncoding encoding_of(NSString *path) {
    char text[100];
    ssize_t length = getxattr([path fileSystemRepresentation], encoding_key, text, sizeof(text) - 1, 0, 0);
    if (length <= 0) return 0;
    text[length] = 0;
    char *number = strchr(text, ';');
    CFStringEncoding encoding = number ? (CFStringEncoding)strtoul(number + 1, NULL, 10) : kCFStringEncodingInvalidId;
    if (number) *number = 0;
    if (!number || !CFStringIsEncodingAvailable(encoding)) {
        CFStringRef name = CFStringCreateWithCString(NULL, text, kCFStringEncodingASCII);
        encoding = name ? CFStringConvertIANACharSetNameToEncoding(name) : kCFStringEncodingInvalidId;
        if (name) CFRelease(name);
    }
    return encoding == kCFStringEncodingInvalidId ? 0 : CFStringConvertEncodingToNSStringEncoding(encoding);
}
// The encoding that the first bytes show.
static NSStringEncoding marked(NSData *data) {
    const unsigned char *one = [data bytes];
    NSUInteger length = [data length];
    if (length >= 4 && ((!one[0] && !one[1] && one[2] == 0xfe && one[3] == 0xff) ||
                        (one[0] == 0xff && one[1] == 0xfe && !one[2] && !one[3])))
        return NSUTF32StringEncoding;
    if (length >= 2 && ((one[0] == 0xfe && one[1] == 0xff) || (one[0] == 0xff && one[1] == 0xfe)))
        return NSUTF16StringEncoding;
    return length >= 3 && one[0] == 0xef && one[1] == 0xbb && one[2] == 0xbf ? NSUTF8StringEncoding : 0;
}
static NSError *encoding_error(NSInteger code, NSString *path, NSStringEncoding encoding) {
    NSMutableDictionary *info = [NSMutableDictionary dictionaryWithObject:path forKey:NSFilePathErrorKey];
    if (encoding) [info setObject:@(encoding) forKey:NSStringEncodingErrorKey];
    return [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:info];
}

@implementation NSString (NSStringFiles)
- (instancetype)initWithContentsOfFile:(NSString *)path encoding:(NSStringEncoding)encoding error:(NSError **)error {
    CHECK(path, "there is no path");
    NSData *data = [_NSFileRead(path, 0, error) autorelease];
    if (!data) {
        [self release];
        return nil;
    }
    self = [self initWithData:data encoding:encoding];
    if (!self && error) *error = encoding_error(NSFileReadInapplicableStringEncodingError, path, encoding);
    return self;
}
- (instancetype)initWithContentsOfFile:(NSString *)path
                          usedEncoding:(NSStringEncoding *)used
                                 error:(NSError **)error {
    CHECK(path, "there is no path");
    NSData *data = [_NSFileRead(path, 0, error) autorelease];
    if (!data) {
        [self release];
        return nil;
    }
    NSStringEncoding encoding = marked(data);
    if (!encoding) encoding = encoding_of(path);
    if (!encoding) encoding = NSUTF8StringEncoding;
    self = [self initWithData:data encoding:encoding];
    if (self && used) *used = encoding;
    if (!self && error) *error = encoding_error(NSFileReadUnknownStringEncodingError, path, 0);
    return self;
}
- (instancetype)initWithContentsOfURL:(NSURL *)url encoding:(NSStringEncoding)encoding error:(NSError **)error {
    NSString *path = _NSFilePath(url, YES, error);
    if (path) return [self initWithContentsOfFile:path encoding:encoding error:error];
    [self release];
    return nil;
}
- (instancetype)initWithContentsOfURL:(NSURL *)url usedEncoding:(NSStringEncoding *)used error:(NSError **)error {
    NSString *path = _NSFilePath(url, YES, error);
    if (path) return [self initWithContentsOfFile:path usedEncoding:used error:error];
    [self release];
    return nil;
}
+ (instancetype)stringWithContentsOfFile:(NSString *)path encoding:(NSStringEncoding)encoding error:(NSError **)error {
    return [[[self alloc] initWithContentsOfFile:path encoding:encoding error:error] autorelease];
}
+ (instancetype)stringWithContentsOfFile:(NSString *)path
                            usedEncoding:(NSStringEncoding *)used
                                   error:(NSError **)error {
    return [[[self alloc] initWithContentsOfFile:path usedEncoding:used error:error] autorelease];
}
+ (instancetype)stringWithContentsOfURL:(NSURL *)url encoding:(NSStringEncoding)encoding error:(NSError **)error {
    return [[[self alloc] initWithContentsOfURL:url encoding:encoding error:error] autorelease];
}
+ (instancetype)stringWithContentsOfURL:(NSURL *)url usedEncoding:(NSStringEncoding *)used error:(NSError **)error {
    return [[[self alloc] initWithContentsOfURL:url usedEncoding:used error:error] autorelease];
}
- (BOOL)writeToFile:(NSString *)path
         atomically:(BOOL)atomically
           encoding:(NSStringEncoding)encoding
              error:(NSError **)error {
    CHECK(path, "there is no path");
    NSData *data = [self dataUsingEncoding:encoding];
    if (!data) FAIL(error, encoding_error(NSFileWriteInapplicableStringEncodingError, path, encoding));
    if (!_NSFileWrite(path, data, atomically ? NSDataWritingAtomic : 0, error)) return NO;
    CFStringEncoding its = CFStringConvertNSStringEncodingToEncoding(encoding);
    CFStringRef name = CFStringConvertEncodingToIANACharSetName(its);
    if (name) {
        const char *text = [[NSString stringWithFormat:@"%@;%u", name, its] UTF8String];
        setxattr([path fileSystemRepresentation], encoding_key, text, strlen(text), 0, 0);
    }
    return YES;
}
- (BOOL)writeToURL:(NSURL *)url
        atomically:(BOOL)atomically
          encoding:(NSStringEncoding)encoding
             error:(NSError **)error {
    NSString *path = _NSFilePath(url, NO, error);
    return path && [self writeToFile:path atomically:atomically encoding:encoding error:error];
}
@end

#pragma mark Collections, as property lists

static id list_from(NSString *path, CFTypeID type, NSError **error) {
    NSData *data = [_NSFileRead(path, 0, error) autorelease];
    if (!data) return nil;
    CFErrorRef failed = NULL;
    id list = [(id)CFPropertyListCreateWithData(NULL, (CFDataRef)data, kCFPropertyListImmutable, NULL, &failed) autorelease];
    [(id)failed autorelease];
    if (list && CFGetTypeID(list) == type) return list;
    if (!failed) failed = (CFErrorRef)encoding_error(NSFileReadCorruptFileError, path, 0);
    FAIL(error, (NSError *)failed);
}
static BOOL list_to(id list, NSString *path, BOOL atomically, NSError **error) {
    CFErrorRef failed = NULL;
    NSData *data = [(id)CFPropertyListCreateData(NULL, list, kCFPropertyListXMLFormat_v1_0, 0, &failed) autorelease];
    [(id)failed autorelease];
    if (!data) FAIL(error, (NSError *)failed);
    return _NSFileWrite(path, data, atomically ? NSDataWritingAtomic : 0, error);
}

#define FROM_FILES(Type, type) \
    -(instancetype)initWithContentsOfFile : (NSString *)path { \
        id list = path ? list_from(path, CF##Type##GetTypeID(), NULL) : nil; \
        if (list) return [self initWith##Type:list]; \
        [self release]; \
        return nil; \
    } \
    -(instancetype)initWithContentsOfURL : (NSURL *)url { \
        return [self initWithContentsOfFile:_NSFilePath(url, YES, NULL)]; \
    } \
    -(instancetype)initWithContentsOfURL : (NSURL *)url error : (NSError **)error { \
        NSString *path = _NSFilePath(url, YES, error); \
        id list = path ? list_from(path, CF##Type##GetTypeID(), error) : nil; \
        if (list) return [self initWith##Type:list]; \
        [self release]; \
        return nil; \
    } \
    +(instancetype)type##WithContentsOfFile : (NSString *)path { \
        return [[[self alloc] initWithContentsOfFile:path] autorelease]; \
    } \
    +(instancetype)type##WithContentsOfURL : (NSURL *)url { \
        return [[[self alloc] initWithContentsOfURL:url] autorelease]; \
    } \
    +(instancetype)type##WithContentsOfURL : (NSURL *)url error : (NSError **)error { \
        return [[[self alloc] initWithContentsOfURL:url error:error] autorelease]; \
    } \
    -(BOOL)writeToFile : (NSString *)path atomically : (BOOL)atomically { \
        return path && list_to(self, path, atomically, NULL); \
    } \
    -(BOOL)writeToURL : (NSURL *)url atomically : (BOOL)atomically { \
        NSString *path = _NSFilePath(url, NO, NULL); \
        return path && list_to(self, path, atomically, NULL); \
    } \
    -(BOOL)writeToURL : (NSURL *)url error : (NSError **)error { \
        NSString *path = _NSFilePath(url, NO, error); \
        return path && list_to(self, path, YES, error); \
    }

@implementation NSArray (NSArrayFiles)
FROM_FILES(Array, array)
@end
@implementation NSDictionary (NSDictionaryFiles)
FROM_FILES(Dictionary, dictionary)
@end
