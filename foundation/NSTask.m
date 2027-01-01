// SPDX-License-Identifier: Apache-2.0
// Another program, started and waited for.
#import "files.h"
#import "threads.h"
#include <fcntl.h>
#include <pthread/spawn.h>
#include <signal.h>
#include <spawn.h>
#include <stdatomic.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

extern char ***_NSGetEnviron(void);

NSNotificationName const NSTaskDidTerminateNotification = @"NSTaskDidTerminateNotification";

@implementation NSTask {
    NSURL *_program, *_directory;
    NSArray *_arguments;
    NSDictionary *_environment;
    id _streams[3];
    void (^_handler)(NSTask *);
    NSQualityOfService _quality;
    pid_t _process;
    dispatch_group_t _running; // Left when the program is over.
    dispatch_source_t _watch;
    atomic_int _status; // As the kernel tells it, or what none is.
}
#define NONE INT_MIN

+ (NSTask *)launchedTaskWithExecutableURL:(NSURL *)url
                                arguments:(NSArray<NSString *> *)arguments
                                    error:(NSError **)error
                       terminationHandler:(void (^)(NSTask *))handler {
    NSTask *task = [[self new] autorelease];
    task.executableURL = url;
    task.arguments = arguments;
    task.terminationHandler = handler;
    return [task launchAndReturnError:error] ? task : nil;
}
+ (NSTask *)launchedTaskWithLaunchPath:(NSString *)path arguments:(NSArray<NSString *> *)arguments {
    NSTask *task = [[self new] autorelease];
    task.launchPath = path;
    task.arguments = arguments;
    [task launch];
    return task;
}
- (instancetype)init {
    if ((self = [super init])) {
        _status = NONE;
        _quality = NSQualityOfServiceDefault;
    }
    return self;
}
- (void)dealloc {
    [_program release];
    [_directory release];
    [_arguments release];
    [_environment release];
    for (int i = 0; i < 3; i++) [_streams[i] release];
    [_handler release];
    if (_running) dispatch_release(_running);
    [super dealloc];
}

#define SETTABLE(Type, name, setName, variable, how) \
    -(Type)name { \
        return variable; \
    } \
    -(void)setName : (Type)value { \
        CHECK(!_process, "the task was launched already"); \
        Type old = variable; \
        variable = [value how]; \
        [old release]; \
    }
SETTABLE(NSURL *, executableURL, setExecutableURL, _program, copy)
SETTABLE(NSArray *, arguments, setArguments, _arguments, copy)
SETTABLE(NSDictionary *, environment, setEnvironment, _environment, copy)
SETTABLE(NSURL *, currentDirectoryURL, setCurrentDirectoryURL, _directory, copy)
SETTABLE(id, standardInput, setStandardInput, _streams[0], retain)
SETTABLE(id, standardOutput, setStandardOutput, _streams[1], retain)
SETTABLE(id, standardError, setStandardError, _streams[2], retain)
- (void (^)(NSTask *))terminationHandler {
    @synchronized(self) {
        return [[_handler retain] autorelease];
    }
}
- (void)setTerminationHandler:(void (^)(NSTask *))handler {
    @synchronized(self) {
        id old = _handler;
        _handler = [handler copy];
        [old release];
    }
}
- (NSQualityOfService)qualityOfService {
    return _quality;
}
- (void)setQualityOfService:(NSQualityOfService)quality {
    CHECK(!_process, "the task was launched already");
    _quality = quality;
}
- (NSString *)launchPath {
    return _program.path;
}
- (void)setLaunchPath:(NSString *)path {
    self.executableURL = path ? [NSURL fileURLWithPath:path] : nil;
}
- (NSString *)currentDirectoryPath {
    return _directory ? _directory.path : [NSFileManager defaultManager].currentDirectoryPath;
}
- (void)setCurrentDirectoryPath:(NSString *)path {
    self.currentDirectoryURL = path ? [NSURL fileURLWithPath:path isDirectory:YES] : nil;
}

// The file that the program has as its `i`th.
static int fileOf(id stream, int i) {
    if ([stream isKindOfClass:[NSPipe class]])
        stream = i ? [stream fileHandleForWriting] : [stream fileHandleForReading];
    return [stream fileDescriptor];
}
// Strings for the kernel, in memory that goes with the data.
static char **stringsOf(NSArray<NSString *> *all, NSMutableData *held) {
    held.length = (all.count + 1) * sizeof(char *);
    char **strings = held.mutableBytes;
    for (NSString *one in all) *strings++ = (char *)one.fileSystemRepresentation;
    return held.mutableBytes;
}
- (void)launch {
    NSError *error = nil;
    if (![self launchAndReturnError:&error])
        [NSException raise:NSInvalidArgumentException format:@"%@", error.localizedDescription];
}
- (BOOL)launchAndReturnError:(NSError **)error {
    CHECK(!_process, "the task was launched already");
    CHECK(_program, "there is no launch path");
    NSString *path = _NSFilePath(_program, YES, error);
    if (!path) return NO;
    struct stat what;
    if (stat(path.fileSystemRepresentation, &what)) FAIL(error, _NSFileError(errno, errno != ENOENT, path));
    if (S_ISDIR(what.st_mode) || access(path.fileSystemRepresentation, X_OK))
        FAIL(error, _NSFileError(EACCES, YES, path));

    NSMutableArray *arguments = [NSMutableArray arrayWithObject:path], *environment = [NSMutableArray array];
    if (_arguments) [arguments addObjectsFromArray:_arguments];
    for (NSString *name in _environment)
        [environment addObject:[NSString stringWithFormat:@"%@=%@", name, _environment[name]]];
    NSMutableData *held = [NSMutableData data], *other = [NSMutableData data];

    posix_spawn_file_actions_t files;
    posix_spawnattr_t how;
    posix_spawn_file_actions_init(&files);
    posix_spawnattr_init(&how);
    for (int i = 0; i < 3; i++) {
        if (_streams[i])
            posix_spawn_file_actions_adddup2(&files, fileOf(_streams[i], i), i);
        else
            posix_spawn_file_actions_addinherit_np(&files, i);
    }
    if (_directory) posix_spawn_file_actions_addchdir_np(&files, _directory.fileSystemRepresentation);
    // It has no other file of this program, and takes every signal as if nothing had been done to it.
    sigset_t all, none;
    sigfillset(&all);
    sigemptyset(&none);
    posix_spawnattr_setsigdefault(&how, &all);
    posix_spawnattr_setsigmask(&how, &none);
    posix_spawnattr_setflags(&how, POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK);
    if (_quality == NSQualityOfServiceBackground || _quality == NSQualityOfServiceUtility)
        posix_spawnattr_set_qos_class_np(&how, (qos_class_t)_quality);
    pid_t process = 0;
    int failed = posix_spawn(&process, path.fileSystemRepresentation, &files, &how, stringsOf(arguments, held),
                             _environment ? stringsOf(environment, other) : *_NSGetEnviron());
    posix_spawn_file_actions_destroy(&files);
    posix_spawnattr_destroy(&how);
    if (failed) FAIL(error, _NSFileError(failed, YES, path));
    _process = process;

    // The end of a pipe that the program has is not this one's any more: who reads the other sees when it is over.
    for (int i = 0; i < 3; i++)
        if ([_streams[i] isKindOfClass:[NSPipe class]])
            [i ? [_streams[i] fileHandleForWriting] : [_streams[i] fileHandleForReading] closeFile];
    [self _watch];
    return YES;
}
- (void)_watch {
    _running = dispatch_group_create();
    dispatch_group_enter(_running);
    CFRunLoopRef loop = (CFRunLoopRef)CFRetain(CFRunLoopGetCurrent());
    // The block keeps the task until the program is over.
    _watch = dispatch_source_create(DISPATCH_SOURCE_TYPE_PROC, (uintptr_t)_process, DISPATCH_PROC_EXIT,
                                    dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0));
    dispatch_source_set_event_handler(_watch, ^{
        int status = 0;
        pid_t answer;
        while ((answer = waitpid(_process, &status, WNOHANG)) < 0 && errno == EINTR) {}
        if (!answer) return;
        dispatch_source_cancel(_watch);
        [self _isOver:answer < 0 ? 0 : status on:loop];
    });
    dispatch_source_set_cancel_handler(_watch, ^{
        CFRelease(loop);
        dispatch_release(_watch);
    });
    dispatch_resume(_watch);
}
- (void)_isOver:(int)status on:(CFRunLoopRef)loop {
    _status = status;
    dispatch_group_leave(_running);
    void (^handler)(NSTask *) = self.terminationHandler;
    if (handler) {
        handler(self);
        self.terminationHandler = nil;
    } else {
        CFRunLoopPerformBlock(loop, kCFRunLoopCommonModes, ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:NSTaskDidTerminateNotification object:self];
        });
    }
    CFRunLoopWakeUp(loop);
}

- (int)processIdentifier {
    return _process;
}
- (BOOL)isRunning {
    return _process && _status == NONE;
}
- (int)terminationStatus {
    CHECK(_process, "the task was not launched");
    CHECK(_status != NONE, "the task is still running");
    return WIFSIGNALED(_status) ? WTERMSIG(_status) : WEXITSTATUS(_status);
}
- (NSTaskTerminationReason)terminationReason {
    CHECK(_process, "the task was not launched");
    CHECK(_status != NONE, "the task is still running");
    return WIFSIGNALED(_status) ? NSTaskTerminationReasonUncaughtSignal : NSTaskTerminationReasonExit;
}
- (BOOL)_signal:(int)number {
    CHECK(_process, "the task was not launched");
    return self.isRunning && !kill(_process, number);
}
- (void)interrupt {
    [self _signal:SIGINT];
}
- (void)terminate {
    [self _signal:SIGTERM];
}
- (BOOL)suspend {
    return [self _signal:SIGSTOP];
}
- (BOOL)resume {
    return [self _signal:SIGCONT];
}
- (void)waitUntilExit {
    CHECK(_process, "the task was not launched");
    // The run loop goes on, and may have nothing to wait for.
    while (self.isRunning) {
        @autoreleasepool {
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate date]];
            dispatch_group_wait(_running, dispatch_time(DISPATCH_TIME_NOW, 20 * (int64_t)NSEC_PER_MSEC));
        }
    }
}
@end
