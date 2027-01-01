// SPDX-License-Identifier: Apache-2.0
// Other programs, up to where the kernel would start one: the bench starts none.
#import <Foundation/Foundation.h>
#include <bench.h>

#define THROWS(what) \
    do { \
        BOOL thrown = NO; \
        @try { \
            (void)(what); \
        } @catch (NSException * exception) { thrown = YES; } \
        CHECK(thrown); \
    } while (0)

int bench_main(void) {
    @autoreleasepool {
        NSTask *task = [NSTask new];
        NSError *error = nil;
        THROWS([task launchAndReturnError:&error]);
        THROWS(task.terminationStatus);
        THROWS([task terminate]);
        CHECK(!task.running && task.processIdentifier == 0 && !task.standardOutput);
        task.launchPath = @"/no/such/program";
        task.arguments = @[ @"one" ];
        task.standardOutput = [NSPipe pipe];
        CHECK([task.executableURL isEqual:[NSURL fileURLWithPath:@"/no/such/program"]]);
        CHECK(![task launchAndReturnError:&error]);
        CHECK([error.domain isEqual:NSCocoaErrorDomain] && error.code == NSFileNoSuchFileError);
        THROWS([task launch]);
        // A file that is no program.
        NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:@"tasks.txt"];
        CHECK([@"text" writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL]);
        task.launchPath = path;
        CHECK(![task launchAndReturnError:&error] && error.code == NSFileReadNoPermissionError);
        CHECK(!task.running);
        [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
        CHECK([task.currentDirectoryPath isEqual:[NSFileManager defaultManager].currentDirectoryPath]);
        task.currentDirectoryPath = @"/usr";
        CHECK([task.currentDirectoryURL.path isEqual:@"/usr"]);
    }
    return bench_wrong;
}
