// SPDX-License-Identifier: Apache-2.0
// What is taken back, and notifications that wait for the run loop.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(one, other) \
    do { \
        id its_ = (one), expected_ = (other); \
        if (![its_ isEqual:expected_]) NSLog(@"line %d: %@ and not %@", __LINE__, its_, expected_); \
        CHECK([its_ isEqual:expected_]); \
    } while (0)
#define THROWS(what) \
    do { \
        BOOL thrown = NO; \
        @try { \
            (void)(what); \
        } @catch (NSException * exception) { thrown = YES; } \
        CHECK(thrown); \
    } while (0)

@interface Page : NSObject
@property NSUndoManager *manager;
@property NSString *text;
@property int size;
@property NSMutableArray *told;
@end
@implementation Page
- (void)change:(NSString *)text {
    [self.manager registerUndoWithTarget:self selector:@selector(change:) object:self.text];
    [self.manager setActionName:@"Typing"];
    self.text = text;
}
- (void)grow:(int)size by:(double)much {
    [[self.manager prepareWithInvocationTarget:self] grow:self.size by:-much];
    self.size = size;
}
- (void)hear:(NSNotification *)note {
    [self.told addObject:note.userInfo[@"n"] ?: note.name];
}
@end

static void turn(void) { [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate date]]; }

static void undo(void) {
    Page *page = [Page new];
    NSUndoManager *manager = page.manager = [NSUndoManager new];
    page.text = @"";
    [manager undo];
    CHECK(!manager.canUndo && !manager.canRedo);
    IS(manager.undoMenuItemTitle, @"Undo");
    [page change:@"a"];
    [page change:@"ab"];
    CHECK(manager.groupingLevel == 1 && manager.canUndo);
    turn();
    CHECK(manager.groupingLevel == 0);
    [page change:@"abc"];
    turn();
    IS(manager.undoMenuItemTitle, @"Undo Typing");
    [manager undo];
    IS(page.text, @"ab");
    CHECK(manager.canRedo);
    [manager undo];
    IS(page.text, @"");
    CHECK(!manager.canUndo);
    [manager redo];
    [manager redo];
    IS(page.text, @"abc");
    CHECK(!manager.canRedo);
    IS(manager.undoActionName, @"Typing");
    [manager undo];
    [page change:@"x"];
    CHECK(!manager.canRedo);
    // Before the event is over.
    [manager undo];
    IS(page.text, @"ab");
    CHECK(!manager.undoing && manager.groupingLevel == 0);

    [manager removeAllActions];
    manager.groupsByEvent = NO;
    THROWS([page change:@"no"]);
    THROWS([manager endUndoGrouping]);
    [manager beginUndoGrouping];
    [page grow:10 by:2.5];
    [page grow:20 by:1];
    [manager endUndoGrouping];
    [manager undo];
    CHECK(page.size == 0);
    [manager redo];
    CHECK(page.size == 20);
    [manager disableUndoRegistration];
    [page grow:30 by:1];
    [manager enableUndoRegistration];
    THROWS([manager enableUndoRegistration]);
    [manager removeAllActionsWithTarget:page];
    CHECK(!manager.canUndo);
    manager.levelsOfUndo = 2;
    for (int i = 1; i <= 4; i++) {
        [manager beginUndoGrouping];
        [page grow:i by:0];
        [manager endUndoGrouping];
    }
    while (manager.canUndo) [manager undo];
    CHECK(page.size == 2 && manager.redoCount == 2);
}

static void notifications(void) {
    Page *page = [Page new];
    page.told = [NSMutableArray array];
    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    NSNotificationQueue *queue = [NSNotificationQueue defaultQueue];
    CHECK(queue == [NSNotificationQueue defaultQueue]);
    for (NSString *name in @[ @"A", @"B" ]) [center addObserver:page selector:@selector(hear:) name:name object:nil];
    NSNotification * (^note)(NSString *, int) = ^(NSString *name, int n) {
        return [NSNotification notificationWithName:name object:page userInfo:@{@"n" : @(n)}];
    };
    [queue enqueueNotification:note(@"A", 1) postingStyle:NSPostWhenIdle];
    [queue enqueueNotification:note(@"B", 2) postingStyle:NSPostASAP];
    [queue enqueueNotification:note(@"B", 3) postingStyle:NSPostASAP];
    [queue enqueueNotification:note(@"B", 4)
                  postingStyle:NSPostASAP
                  coalesceMask:NSNotificationNoCoalescing
                      forModes:nil];
    [queue enqueueNotification:note(@"B", 5)
                  postingStyle:NSPostASAP
                  coalesceMask:NSNotificationNoCoalescing
                      forModes:@[ @"other" ]];
    CHECK(page.told.count == 0);
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    IS(page.told, (@[ @3, @4, @1 ]));
    [queue enqueueNotification:note(@"A", 6) postingStyle:NSPostNow];
    IS(page.told.lastObject, @6);
    [queue enqueueNotification:note(@"A", 7) postingStyle:NSPostASAP];
    [queue dequeueNotificationsMatching:note(@"A", 0) coalesceMask:NSNotificationCoalescingOnName];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    CHECK(page.told.count == 4);
    [center removeObserver:page];
}

int bench_main(void) {
    @autoreleasepool {
        undo();
        notifications();
    }
    return bench_wrong;
}
