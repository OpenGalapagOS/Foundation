// SPDX-License-Identifier: Apache-2.0
// Open files and pipes.
#import "files.h"
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <pthread.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

extern id objc_initWeak(id *place, id object);
extern id objc_loadWeakRetained(id *place);
extern void objc_destroyWeak(id *place);

NSString *const NSFileHandleOperationException = @"NSFileHandleOperationException";
#define NAME(type, name) type const NSFileHandle##name = @"NSFileHandle" #name;
// clang-format off
NAME(NSNotificationName, ReadCompletionNotification)
NAME(NSNotificationName, ReadToEndOfFileCompletionNotification)
NAME(NSNotificationName, ConnectionAcceptedNotification)
NAME(NSNotificationName, DataAvailableNotification)
NAME(NSString *, NotificationDataItem)
NAME(NSString *, NotificationFileHandleItem)
// clang-format on

@interface NSFileHandle () {
    int _file;
    BOOL _closes;
    // One is told of what comes, the other of room for more.
    dispatch_source_t _sources[2];
    id _handlers[2];
}
@end
@implementation NSFileHandle
- (instancetype)init {
    [self release];
    return nil;
}
- (instancetype)initWithFileDescriptor:(int)file closeOnDealloc:(BOOL)closes {
    if ((self = [super init])) {
        _file = file;
        _closes = closes;
    }
    return self;
}
- (instancetype)initWithFileDescriptor:(int)file {
    return [self initWithFileDescriptor:file closeOnDealloc:NO];
}
- (void)dealloc {
    [self setReadabilityHandler:nil];
    [self setWriteabilityHandler:nil];
    if (_closes && _file >= 0) close(_file);
    [super dealloc];
}
static id opened(Class class, NSString *path, int how, NSError **error) {
    int file = open([path fileSystemRepresentation], how | O_CLOEXEC);
    if (file < 0) FAIL(error, _NSFileError(errno, how == O_RDONLY, path));
    return [[[class alloc] initWithFileDescriptor:file closeOnDealloc:YES] autorelease];
}
#define OPENS(message, to, how) \
    +(instancetype)fileHandleFor##message##AtPath : (NSString *)path { \
        return path ? opened(self, path, how, NULL) : nil; \
    } \
    +(instancetype)fileHandleFor##message##to : (NSURL *)url error : (NSError **)error { \
        NSString *path = _NSFilePath(url, how == O_RDONLY, error); \
        return path ? opened(self, path, how, error) : nil; \
    }
// clang-format off
OPENS(Reading, FromURL, O_RDONLY)
OPENS(Writing, ToURL, O_WRONLY)
OPENS(Updating, URL, O_RDWR)
// clang-format on

#define ALWAYS(name, number) \
    +(NSFileHandle *)fileHandleWithStandard##name { \
        static NSFileHandle *handle; \
        static dispatch_once_t once; \
        dispatch_once(&once, ^{ handle = [[NSFileHandle alloc] initWithFileDescriptor:number closeOnDealloc:NO]; }); \
        return handle; \
    }
ALWAYS(Input, STDIN_FILENO)
ALWAYS(Output, STDOUT_FILENO)
ALWAYS(Error, STDERR_FILENO)
+ (NSFileHandle *)fileHandleWithNullDevice {
    static NSFileHandle *handle;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        handle = [[NSFileHandle alloc] initWithFileDescriptor:open("/dev/null", O_RDWR | O_CLOEXEC) closeOnDealloc:NO];
    });
    return handle;
}
- (int)fileDescriptor {
    if (_file < 0) [NSException raise:NSFileHandleOperationException format:@"the file is closed"];
    return _file;
}

#pragma mark Reading and writing

// Reads until there is as much as is asked for, or until the end.
- (NSData *)_read:(NSUInteger)length once:(BOOL)once error:(NSError **)error {
    struct stat its;
    size_t room = MIN(length, 65536), at = 0;
    off_t place;
    if (!once && !fstat(_file, &its) && S_ISREG(its.st_mode) && (place = lseek(_file, 0, SEEK_CUR)) >= 0)
        room = MIN(length, (size_t)MAX(its.st_size - place, 0) + 1);
    char *bytes = malloc(room ? room : 1);
    while (at < length) {
        if (at == room) bytes = realloc(bytes, room = MIN(length, 2 * room));
        ssize_t more = read(_file, bytes + at, MIN(room - at, INT_MAX));
        if (more < 0 && errno == EINTR) continue;
        if (more < 0) {
            int failed = errno;
            free(bytes);
            FAIL(error, _NSFileError(failed, YES, nil));
        }
        at += (size_t)more;
        if (more == 0 || once) break;
    }
    return [[[NSData alloc] initWithBytesNoCopy:realloc(bytes, at ? at : 1) length:at] autorelease];
}
- (NSData *)readDataToEndOfFileAndReturnError:(NSError **)error {
    return [self _read:NSUIntegerMax once:NO error:error];
}
- (NSData *)readDataUpToLength:(NSUInteger)length error:(NSError **)error {
    return [self _read:length once:NO error:error];
}
- (BOOL)writeData:(NSData *)data error:(NSError **)error {
    CHECK(data, "there is no data");
    __block int failed = 0;
    [data enumerateByteRangesUsingBlock:^(const void *bytes, NSRange range, BOOL *stop) {
        for (size_t at = 0; at < range.length && !failed;) {
            ssize_t more = write(_file, (const char *)bytes + at, MIN(range.length - at, INT_MAX));
            if (more < 0 && errno != EINTR) failed = errno;
            if (more > 0) at += (size_t)more;
        }
        *stop = failed != 0;
    }];
    if (failed) FAIL(error, _NSFileError(failed, NO, nil));
    return YES;
}
#define DONE(well) \
    if (well) return YES; \
    FAIL(error, _NSFileError(errno, NO, nil))
- (BOOL)getOffset:(unsigned long long *)offset error:(NSError **)error {
    off_t place = lseek(_file, 0, SEEK_CUR);
    if (place >= 0) *offset = (unsigned long long)place;
    DONE(place >= 0);
}
- (BOOL)seekToEndReturningOffset:(unsigned long long *)offset error:(NSError **)error {
    off_t place = lseek(_file, 0, SEEK_END);
    if (place >= 0 && offset) *offset = (unsigned long long)place;
    DONE(place >= 0);
}
- (BOOL)seekToOffset:(unsigned long long)offset error:(NSError **)error {
    DONE(lseek(_file, (off_t)offset, SEEK_SET) >= 0);
}
- (BOOL)truncateAtOffset:(unsigned long long)offset error:(NSError **)error {
    DONE(!ftruncate(_file, (off_t)offset) && lseek(_file, (off_t)offset, SEEK_SET) >= 0);
}
- (BOOL)synchronizeAndReturnError:(NSError **)error {
    DONE(!fsync(_file) || errno == EINVAL || errno == ENOTSUP);
}
- (BOOL)closeAndReturnError:(NSError **)error {
    [self setReadabilityHandler:nil];
    [self setWriteabilityHandler:nil];
    int file = _file;
    _file = -1;
    DONE(file < 0 || !close(file));
}

// The older ones throw what went wrong.
static void complain(id self, SEL message, NSError *error) {
    int number = (int)[[[error userInfo] objectForKey:NSUnderlyingErrorKey] code];
    [NSException raise:NSFileHandleOperationException
                format:@"*** -[%@ %s]: %s", [self class], sel_getName(message), strerror(number)];
}
#define OR_THROW(expression) \
    NSError *error = nil; \
    if (!(expression)) complain(self, _cmd, error)
- (NSData *)availableData {
    struct stat its;
    BOOL whole = !fstat(_file, &its) && S_ISREG(its.st_mode);
    NSData *data;
    OR_THROW(data = [self _read:whole ? NSUIntegerMax : 65536 once:!whole error:&error]);
    return data;
}
- (NSData *)readDataToEndOfFile {
    NSData *data;
    OR_THROW(data = [self readDataToEndOfFileAndReturnError:&error]);
    return data;
}
- (NSData *)readDataOfLength:(NSUInteger)length {
    NSData *data;
    OR_THROW(data = [self readDataUpToLength:length error:&error]);
    return data;
}
- (void)writeData:(NSData *)data {
    OR_THROW([self writeData:data error:&error]);
}
- (unsigned long long)offsetInFile {
    unsigned long long offset = 0;
    OR_THROW([self getOffset:&offset error:&error]);
    return offset;
}
- (unsigned long long)seekToEndOfFile {
    unsigned long long offset = 0;
    OR_THROW([self seekToEndReturningOffset:&offset error:&error]);
    return offset;
}
- (void)seekToFileOffset:(unsigned long long)offset {
    OR_THROW([self seekToOffset:offset error:&error]);
}
- (void)truncateFileAtOffset:(unsigned long long)offset {
    OR_THROW([self truncateAtOffset:offset error:&error]);
}
- (void)synchronizeFile {
    OR_THROW([self synchronizeAndReturnError:&error]);
}
- (void)closeFile {
    OR_THROW([self closeAndReturnError:&error]);
}

#pragma mark Being told

// Works away from the thread that asks, and tells of it there. `work` gives what the notification has in it.
- (void)_modes:(NSArray *)modes tell:(NSNotificationName)name of:(NSDictionary * (^)(void))work {
    CFRunLoopRef loop = (CFRunLoopRef)CFRetain(CFRunLoopGetCurrent());
    modes = [modes ?: @[ NSDefaultRunLoopMode ] copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            NSDictionary *info = work();
            CFRunLoopPerformBlock(loop, modes, ^{
                [[NSNotificationCenter defaultCenter] postNotificationName:name object:self userInfo:info];
            });
            CFRunLoopWakeUp(loop);
        }
        [modes release];
        CFRelease(loop);
    });
}
- (void)_modes:(NSArray *)modes read:(BOOL)whole {
    (void)self.fileDescriptor;
    [self
        _modes:modes
          tell:whole ? NSFileHandleReadToEndOfFileCompletionNotification : NSFileHandleReadCompletionNotification
            of:^{
                NSError *error = nil;
                NSData *data = [self _read:whole ? NSUIntegerMax : 65536 once:!whole error:&error];
                NSError *reason = error.userInfo[NSUnderlyingErrorKey];
                return error
                           ? @{NSFileHandleNotificationDataItem : [NSData data],
                               @"NSFileHandleError" : @(reason.code)}
                           : @{NSFileHandleNotificationDataItem : data};
            }];
}
- (void)readInBackgroundAndNotifyForModes:(NSArray *)modes {
    [self _modes:modes read:NO];
}
- (void)readToEndOfFileInBackgroundAndNotifyForModes:(NSArray *)modes {
    [self _modes:modes read:YES];
}
- (void)acceptConnectionInBackgroundAndNotifyForModes:(NSArray *)modes {
    int file = self.fileDescriptor;
    [self _modes:modes
            tell:NSFileHandleConnectionAcceptedNotification
              of:^{
                  int other = accept(file, NULL, NULL);
                  if (other < 0) return @{@"NSFileHandleError" : @(errno)};
                  NSFileHandle *its = [[NSFileHandle alloc] initWithFileDescriptor:other closeOnDealloc:YES];
                  return @{NSFileHandleNotificationFileHandleItem : [its autorelease]};
              }];
}
- (void)waitForDataInBackgroundAndNotifyForModes:(NSArray *)modes {
    struct pollfd asked = {.fd = self.fileDescriptor, .events = POLLIN};
    [self _modes:modes
            tell:NSFileHandleDataAvailableNotification
              of:^{
                  struct pollfd answered = asked;
                  while (poll(&answered, 1, -1) < 0 && errno == EINTR) continue;
                  return (NSDictionary *)nil;
              }];
}
#define WITHOUT_MODES(message) \
    -(void)message { \
        [self message##ForModes:nil]; \
    }
WITHOUT_MODES(readInBackgroundAndNotify)
WITHOUT_MODES(readToEndOfFileInBackgroundAndNotify)
WITHOUT_MODES(acceptConnectionInBackgroundAndNotify)
WITHOUT_MODES(waitForDataInBackgroundAndNotify)

- (id)_handler:(int)which {
    @synchronized(self) {
        return [[_handlers[which] retain] autorelease];
    }
}
- (void)_set:(int)which handler:(void (^)(NSFileHandle *))handler {
    if (!handler && !_handlers[which]) return;
    @synchronized(self) {
        if (_sources[which]) {
            dispatch_source_cancel(_sources[which]);
            dispatch_release(_sources[which]);
            _sources[which] = nil;
        }
        [_handlers[which] autorelease];
        _handlers[which] = [handler copy];
        if (!handler || _file < 0) return;
        // The source has a file of its own, so that it can end after the other is closed.
        int file = dup(_file);
        dispatch_queue_t queue = dispatch_queue_create("NSFileHandle", NULL);
        _sources[which] = dispatch_source_create(which ? DISPATCH_SOURCE_TYPE_WRITE : DISPATCH_SOURCE_TYPE_READ,
                                                 (uintptr_t)file, 0, queue);
        // It may be about to call when the handle goes.
        id *weak = calloc(1, sizeof(id));
        objc_initWeak(weak, self);
        void (^kept)(NSFileHandle *) = _handlers[which];
        dispatch_source_set_event_handler(_sources[which], ^{
            NSFileHandle *its = objc_loadWeakRetained(weak);
            if (its) kept(its);
            [its release];
        });
        dispatch_source_set_cancel_handler(_sources[which], ^{
            close(file);
            objc_destroyWeak(weak);
            free(weak);
        });
        dispatch_resume(_sources[which]);
        dispatch_release(queue);
    }
}
- (void (^)(NSFileHandle *))readabilityHandler {
    return [self _handler:0];
}
- (void)setReadabilityHandler:(void (^)(NSFileHandle *))handler {
    [self _set:0 handler:handler];
}
- (void (^)(NSFileHandle *))writeabilityHandler {
    return [self _handler:1];
}
- (void)setWriteabilityHandler:(void (^)(NSFileHandle *))handler {
    [self _set:1 handler:handler];
}
@end

@interface NSPipe () {
    NSFileHandle *_from, *_to;
}
@end
@implementation NSPipe
+ (NSPipe *)pipe {
    return [[self new] autorelease];
}
- (instancetype)init {
    int both[2];
    if ((self = [super init]) && !pipe(both)) {
        fcntl(both[0], F_SETFD, FD_CLOEXEC);
        fcntl(both[1], F_SETFD, FD_CLOEXEC);
        _from = [[NSFileHandle alloc] initWithFileDescriptor:both[0] closeOnDealloc:YES];
        _to = [[NSFileHandle alloc] initWithFileDescriptor:both[1] closeOnDealloc:YES];
        return self;
    }
    [self release];
    return nil;
}
- (void)dealloc {
    [_from release];
    [_to release];
    [super dealloc];
}
- (NSFileHandle *)fileHandleForReading {
    return _from;
}
- (NSFileHandle *)fileHandleForWriting {
    return _to;
}
@end
