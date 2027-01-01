// SPDX-License-Identifier: Apache-2.0
// Files that are read away from the thread that asks.
#include <bench.h>
#import <Foundation/Foundation.h>

@interface Reader : NSObject {
  @public
    NSMutableArray<NSNotification *> *told;
}
@end
@implementation Reader
- (void)tell:(NSNotification *)notification {
    CHECK([NSThread isMainThread]);
    [told addObject:notification];
}
@end

static NSString *next(Reader *reader) {
    NSDate *end = [NSDate dateWithTimeIntervalSinceNow:5];
    while (!reader->told.count && end.timeIntervalSinceNow > 0)
        [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    NSNotification *first = reader->told.firstObject;
    if (!first) return @"nothing";
    [reader->told removeObjectAtIndex:0];
    NSData *data = first.userInfo[NSFileHandleNotificationDataItem];
    NSString *text = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"-";
    return [NSString stringWithFormat:@"%@ %@", first.name, text];
}

int bench_main(void) {
    @autoreleasepool {
        NSPipe *pipe = [NSPipe pipe];
        NSFileHandle *from = pipe.fileHandleForReading, *to = pipe.fileHandleForWriting;
        Reader *reader = [Reader new];
        reader->told = [NSMutableArray array];
        [[NSNotificationCenter defaultCenter] addObserver:reader selector:@selector(tell:) name:nil object:from];
        [to writeData:[@"one" dataUsingEncoding:NSUTF8StringEncoding]];
        [from readInBackgroundAndNotify];
        CHECK([next(reader) isEqual:@"NSFileHandleReadCompletionNotification one"]);
        [to writeData:[@"two" dataUsingEncoding:NSUTF8StringEncoding]];
        [from waitForDataInBackgroundAndNotify];
        CHECK([next(reader) isEqual:@"NSFileHandleDataAvailableNotification -"]);
        [to writeData:[@" and three" dataUsingEncoding:NSUTF8StringEncoding]];
        [to closeFile];
        [from readToEndOfFileInBackgroundAndNotifyForModes:@[ NSRunLoopCommonModes ]];
        CHECK([next(reader) isEqual:@"NSFileHandleReadToEndOfFileCompletionNotification two and three"]);
        [from readInBackgroundAndNotify];
        CHECK([next(reader) isEqual:@"NSFileHandleReadCompletionNotification "]);
        [[NSNotificationCenter defaultCenter] removeObserver:reader];
        [from closeFile];
        BOOL raised = NO;
        @try {
            [from readInBackgroundAndNotify];
        } @catch (NSException *exception) { raised = YES; }
        CHECK(raised);
    }
    return 0;
}
