// SPDX-License-Identifier: Apache-2.0
// NSProgress: work with parts, who is told of it, and how it is cancelled.
#include <bench.h>
#import <Foundation/Foundation.h>

@interface Watcher : NSObject {
  @public
    NSMutableArray<NSString *> *seen;
}
@end
@implementation Watcher
- (instancetype)init {
    if ((self = [super init])) seen = [NSMutableArray new];
    return self;
}
- (void)observeValueForKeyPath:(NSString *)key ofObject:(id)object change:(NSDictionary *)change context:(void *)c {
    [seen addObject:[NSString stringWithFormat:@"%@ %@ to %@", key, change[NSKeyValueChangeOldKey],
                                               change[NSKeyValueChangeNewKey]]];
}
@end

#define IS(text, wanted) \
    do { \
        NSString *is_ = text; \
        if (![is_ isEqual:wanted]) printf("%d: %s\n", __LINE__, is_.UTF8String ?: "nil"); \
    } while (0)

static void counts(void) {
    NSProgress *one = [NSProgress progressWithTotalUnitCount:4];
    CHECK(one.fractionCompleted == 0 && !one.indeterminate && !one.finished && one.cancellable && !one.pausable);
    one.completedUnitCount = 1;
    CHECK(one.fractionCompleted == 0.25);
    IS(one.localizedDescription, @"25% completed");
    IS(one.localizedAdditionalDescription, @"1 of 4");
    one.completedUnitCount = 4;
    CHECK(one.finished && one.fractionCompleted == 1);
    NSProgress *open = [NSProgress progressWithTotalUnitCount:-1];
    CHECK(open.indeterminate && !open.finished && open.fractionCompleted == 0);
    IS(open.localizedDescription, @"");
    open.localizedDescription = @"Waiting";
    IS(open.localizedDescription, @"Waiting");
    open.localizedDescription = nil;
    IS(open.localizedDescription, @"");
}

static void parts(void) {
    NSProgress *all = [NSProgress progressWithTotalUnitCount:10];
    Watcher *watcher = [Watcher new];
    NSUInteger both = NSKeyValueObservingOptionOld | NSKeyValueObservingOptionNew;
    for (NSString *key in @[ @"fractionCompleted", @"completedUnitCount", @"finished" ])
        [all addObserver:watcher forKeyPath:key options:both context:NULL];
    NSProgress *part = [NSProgress progressWithTotalUnitCount:2 parent:all pendingUnitCount:5];
    [watcher->seen removeAllObjects];
    part.completedUnitCount = 1;
    CHECK(all.fractionCompleted == 0.25 && all.completedUnitCount == 0);
    IS([watcher->seen componentsJoinedByString:@", "], @"fractionCompleted 0 to 0.25");
    [watcher->seen removeAllObjects];
    part.completedUnitCount = 2;
    CHECK(all.fractionCompleted == 0.5 && all.completedUnitCount == 5);
    IS([watcher->seen componentsJoinedByString:@", "], @"completedUnitCount 0 to 5, fractionCompleted 0.25 to 0.5");
    [watcher->seen removeAllObjects];

    // A part that is done already, and one that a function finds by itself.
    NSProgress *done = [NSProgress discreteProgressWithTotalUnitCount:1];
    done.completedUnitCount = 1;
    [all addChild:done withPendingUnitCount:1];
    CHECK(all.completedUnitCount == 6);
    __block NSProgress *inner = nil;
    [all performAsCurrentWithPendingUnitCount:3
                                   usingBlock:^{
                                       CHECK([NSProgress currentProgress] == all);
                                       inner = [NSProgress progressWithTotalUnitCount:3];
                                       CHECK([NSProgress progressWithTotalUnitCount:1].fractionCompleted ==
                                             0); // Only the first one is a part.
                                       inner.completedUnitCount = 1;
                                   }];
    CHECK([NSProgress currentProgress] == nil && all.fractionCompleted == 0.7);
    // Nobody takes this share, so that it is done when the block is.
    [all performAsCurrentWithPendingUnitCount:1 usingBlock:^{}];
    CHECK(all.completedUnitCount == 7 && !all.finished);
    [watcher->seen removeAllObjects];
    inner.completedUnitCount = 3;
    CHECK(all.finished && all.fractionCompleted == 1);
    CHECK([watcher->seen containsObject:@"finished 0 to 1"]);
    for (NSString *key in @[ @"fractionCompleted", @"completedUnitCount", @"finished" ])
        [all removeObserver:watcher forKeyPath:key];

    // Three levels, where the last one ends all.
    NSProgress *top = [NSProgress progressWithTotalUnitCount:1];
    NSProgress *middle = [NSProgress progressWithTotalUnitCount:1 parent:top pendingUnitCount:1];
    NSProgress *bottom = [NSProgress progressWithTotalUnitCount:8 parent:middle pendingUnitCount:1];
    bottom.completedUnitCount = 2;
    CHECK(top.fractionCompleted == 0.25);
    bottom.completedUnitCount = 8;
    CHECK(top.finished && middle.finished && top.completedUnitCount == 1);
    BOOL raised = NO;
    NSProgress *taken = [NSProgress progressWithTotalUnitCount:8 parent:middle pendingUnitCount:1];
    @try {
        [top addChild:taken withPendingUnitCount:1];
    } @catch (NSException *exception) { raised = YES; }
    CHECK(raised);
}

static void stopping(void) {
    NSProgress *all = [NSProgress progressWithTotalUnitCount:2];
    NSProgress *part = [NSProgress progressWithTotalUnitCount:2 parent:all pendingUnitCount:1];
    __block int cancelled = 0, paused = 0, resumed = 0;
    part.cancellationHandler = ^{ cancelled++; };
    part.pausingHandler = ^{ paused++; };
    part.resumingHandler = ^{ resumed++; };
    [all pause];
    CHECK(all.paused && part.paused && paused == 1);
    [all resume];
    CHECK(!part.paused && resumed == 1);
    [all cancel];
    [all cancel];
    CHECK(all.cancelled && part.cancelled && cancelled == 1);
    all.cancellationHandler = ^{ cancelled++; };
    CHECK(cancelled == 2);
    NSProgress *late = [NSProgress progressWithTotalUnitCount:2 parent:all pendingUnitCount:1];
    CHECK(late.cancelled);
}

static void files(void) {
    NSProgress *one = [NSProgress progressWithTotalUnitCount:3000000];
    one.kind = NSProgressKindFile;
    one.fileOperationKind = NSProgressFileOperationKindDownloading;
    one.fileURL = [NSURL fileURLWithPath:@"/tmp/a picture.png"];
    one.completedUnitCount = 1500000;
    IS(one.localizedDescription, @"Downloading “a picture.png”…");
    IS(one.localizedAdditionalDescription, @"1.5 MB of 3 MB");
    one.throughput = @100000;
    one.estimatedTimeRemaining = @15;
    // No language is chosen here, so the unit is its sign.
    IS(one.localizedAdditionalDescription, @"1.5 MB of 3 MB (100 KB/sec), about 15 s remaining");
    one.fileTotalCount = @4;
    IS(one.localizedDescription, @"Downloading 4 files…");
    CHECK([one.userInfo[NSProgressFileTotalCountKey] isEqual:@4]);
}

static void threads(void) {
    NSProgress *all = [NSProgress progressWithTotalUnitCount:400];
    NSMutableArray<NSProgress *> *parts = [NSMutableArray array];
    for (int i = 0; i < 4; i++) {
        [parts addObject:[NSProgress progressWithTotalUnitCount:100 parent:all pendingUnitCount:100]];
    }
    dispatch_apply(4, NULL, ^(size_t at) {
        for (int i = 1; i <= 100; i++) parts[at].completedUnitCount = i;
    });
    CHECK(all.finished && all.completedUnitCount == 400);
}

int bench_main(void) {
    @autoreleasepool {
        counts();
        parts();
        stopping();
        files();
        threads();
    }
    return 0;
}
