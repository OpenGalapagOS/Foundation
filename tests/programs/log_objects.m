// SPDX-License-Identifier: Apache-2.0
// Objects in the messages of os_log(3), and NSLog, through logd.
#include <services.h>
#import <Foundation/Foundation.h>
#include <os/log.h>

#define main logd_main
#define os_trace_set_mode(mode) ((void)(mode))
#include "src/launchd/logd/files.c"
#include "src/launchd/logd/main.c"
#undef main

static void *run_logd(void *nothing) {
    logd_main();
    return NULL;
}

struct program programs[] = {{"/usr/libexec/logd", run_logd}, {}};

static bool has(NSString *end) {
    NSString *line = [end stringByAppendingString:@"\n"];
    return comes(^{
        NSString *all = [NSString stringWithContentsOfFile:@LOG_FILE encoding:NSUTF8StringEncoding error:NULL];
        return (int)(all && [all rangeOfString:line].location != NSNotFound);
    }, 1);
}

int bench_main(void) {
    static const char DESCRIPTION[] = {
#embed "src/launchd/logd/org.opengalapagos.logd.plist"
    };
    begin_launchd();
    load(DESCRIPTION, sizeof(DESCRIPTION));
    mkdir("/private/var/log", 0755);

    // A log is an object, which an array keeps and lets go of like any other.
    @autoreleasepool {
        NSMutableArray *logs = [NSMutableArray array];
        for (int i = 0; i < 10; i++) [logs addObject:os_log_create("org.example", "objects")];
        CHECK(logs[0] == logs[9]);
        [logs addObject:OS_LOG_DEFAULT];
    }
    @autoreleasepool {
        os_log_t log = os_log_create("org.example", "objects");
        os_log(log, "%{public}@ and %{public}@, %@", @"섬", @[@1, @"둘"], @"hidden");
        CHECK(has([NSString stringWithFormat:@"[org.example:objects] 섬 and %@, <private>",
                   [@[@1, @"둘"].description stringByReplacingOccurrencesOfString:@"\n" withString:@"\n\t"]]));
        os_log(log, "%{public}@ %{public}@", nil, [NSURL URLWithString:@"https://example.org/"]);
        CHECK(has(@"] (null) https://example.org/"));
        // Its line for the error output is not for this test.
        stderr = fopen("/private/tmp/output", "w");
        NSLog(@"%@ of %d", @"NSLog", 1);
        CHECK(has(@"(Foundation) NSLog of 1") || has(@"] NSLog of 1"));
    }
    return 0;
}
