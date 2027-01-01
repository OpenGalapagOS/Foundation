// SPDX-License-Identifier: Apache-2.0
// How far some work is. A part that is done becomes units of the whole, and is forgotten.
#import "common.h"
#include <os/lock.h>

extern id objc_storeWeak(id *place, id object);
extern id objc_loadWeakRetained(id *place);
extern void objc_destroyWeak(id *place);

#define NAME(type, name) NSProgress##type const NSProgress##name = @"NSProgress" #name;
// clang-format off
NAME(UserInfoKey, EstimatedTimeRemainingKey)
NAME(UserInfoKey, ThroughputKey)
NAME(Kind, KindFile)
NAME(UserInfoKey, FileOperationKindKey)
NAME(FileOperationKind, FileOperationKindDownloading)
NAME(FileOperationKind, FileOperationKindDecompressingAfterDownloading)
NAME(FileOperationKind, FileOperationKindReceiving)
NAME(FileOperationKind, FileOperationKindCopying)
NAME(FileOperationKind, FileOperationKindUploading)
NAME(FileOperationKind, FileOperationKindDuplicating)
NAME(UserInfoKey, FileURLKey)
NAME(UserInfoKey, FileTotalCountKey)
NAME(UserInfoKey, FileCompletedCountKey)
// clang-format on

// Of all trees, which are small and change for a moment. Nobody is told anything while it is held.
static os_unfair_lock tree = OS_UNFAIR_LOCK_INIT;

// The progress that a thread works for, and whether its share has been given to a part.
@interface __NSCurrentProgress : NSObject {
  @public
    NSProgress *_progress;
    int64_t _share;
    BOOL _isGiven;
}
@end
@implementation __NSCurrentProgress
- (void)dealloc {
    [_progress release];
    [super dealloc];
}
@end
static NSMutableArray<__NSCurrentProgress *> *currents(void) {
    NSMutableDictionary *own = [NSThread currentThread].threadDictionary;
    NSMutableArray *all = own[@"NSCurrentProgress"];
    if (!all) own[@"NSCurrentProgress"] = all = [NSMutableArray array];
    return all;
}

@implementation NSProgress {
    int64_t _total, _completed;
    NSMutableArray<NSProgress *> *_parts;
    id _parent;     // weak
    int64_t _share; // of the parent's units
    NSMutableDictionary *_info;
    NSString *_description, *_additional;
    BOOL _cancellable, _pausable, _cancelled, _paused;
    void (^_onCancel)(void), (^_onPause)(void), (^_onResume)(void);
}

#pragma mark Making one

+ (NSProgress *)currentProgress {
    __NSCurrentProgress *last = currents().lastObject;
    return last ? [[last->_progress retain] autorelease] : nil;
}
+ (NSProgress *)progressWithTotalUnitCount:(int64_t)count {
    NSProgress *made = [[[self alloc] initWithParent:[self currentProgress] userInfo:nil] autorelease];
    made.totalUnitCount = count;
    return made;
}
+ (NSProgress *)discreteProgressWithTotalUnitCount:(int64_t)count {
    NSProgress *made = [[[self alloc] initWithParent:nil userInfo:nil] autorelease];
    made.totalUnitCount = count;
    return made;
}
+ (NSProgress *)progressWithTotalUnitCount:(int64_t)count parent:(NSProgress *)parent pendingUnitCount:(int64_t)share {
    NSProgress *made = [self discreteProgressWithTotalUnitCount:count];
    [parent addChild:made withPendingUnitCount:share];
    return made;
}
- (instancetype)init {
    return [self initWithParent:[NSProgress currentProgress] userInfo:nil];
}
- (instancetype)initWithParent:(NSProgress *)parent userInfo:(NSDictionary *)info {
    __NSCurrentProgress *last = parent ? currents().lastObject : nil;
    CHECK(!parent || (last && last->_progress == parent), "the parent is not the current progress");
    if ((self = [super init])) {
        _info = info ? [info mutableCopy] : [NSMutableDictionary new];
        _parts = [NSMutableArray new];
        _cancellable = YES;
        if (last && !last->_isGiven) {
            last->_isGiven = YES;
            [parent addChild:self withPendingUnitCount:last->_share];
        }
    }
    return self;
}
- (void)dealloc {
    objc_destroyWeak(&_parent);
    [_parts release];
    [_info release];
    [_description release];
    [_additional release];
    [_onCancel release];
    [_onPause release];
    [_onResume release];
    [super dealloc];
}

#pragma mark How far it is

static BOOL is_open(int64_t total, int64_t completed) {
    return total < 0 || completed < 0 || (total == 0 && completed == 0);
}
static BOOL is_done(int64_t total, int64_t completed) { return !is_open(total, completed) && completed >= total; }
// With the lock held.
static double fraction(NSProgress *it) {
    if (is_open(it->_total, it->_completed)) return 0;
    if (is_done(it->_total, it->_completed)) return 1;
    double completed = (double)it->_completed;
    for (NSProgress *part in it->_parts) completed += fraction(part) * (double)part->_share;
    return completed / (double)it->_total;
}

// Gives both counts their new values, and tells all that it changes. `part` is one that is added.
- (void)_total:(int64_t)total completed:(int64_t)completed with:(NSProgress *)part share:(int64_t)share {
    // Who is changed, and the units that each gets: this one, and those above. Keys are in the order of the array.
    NSMutableArray<NSProgress *> *all = [NSMutableArray arrayWithObject:self];
    NSMutableArray<NSArray *> *keys = [NSMutableArray array];
    os_unfair_lock_lock(&tree);
    int64_t next_total = total, next = completed + (part && is_done(part->_total, part->_completed) ? share : 0);
    BOOL counts = next != _completed;
    for (NSProgress *it = self; it;) {
        NSMutableArray *its = [NSMutableArray arrayWithObject:@"fractionCompleted"];
        if (counts) [its addObject:@"completedUnitCount"];
        if (next_total != it->_total) [its addObject:@"totalUnitCount"];
        if (is_done(next_total, next) != is_done(it->_total, it->_completed)) [its addObject:@"finished"];
        if (is_open(next_total, next) != is_open(it->_total, it->_completed)) [its addObject:@"indeterminate"];
        [keys addObject:its];
        NSProgress *above = objc_loadWeakRetained(&it->_parent);
        if (!above) break;
        counts = is_done(next_total, next);
        next_total = above->_total;
        next = above->_completed + (counts ? it->_share : 0);
        [all addObject:above];
        [above release];
        it = above;
    }
    os_unfair_lock_unlock(&tree);

    NSUInteger count = all.count;
    for (NSUInteger at = 0; at < count; at++)
        for (NSString *key in keys[at]) [all[at] willChangeValueForKey:key];
    NSMutableArray *gone = [NSMutableArray array];
    os_unfair_lock_lock(&tree);
    _total = total;
    _completed = completed;
    if (part && is_done(part->_total, part->_completed)) {
        _completed += share;
    } else if (part) {
        objc_storeWeak(&part->_parent, self);
        part->_share = share;
        [_parts addObject:part];
    }
    for (NSUInteger at = 0; at + 1 < count && is_done(all[at]->_total, all[at]->_completed); at++) {
        NSProgress *it = all[at], *above = all[at + 1];
        if (![above->_parts containsObject:it]) break;
        [gone addObject:it];
        [above->_parts removeObjectIdenticalTo:it];
        above->_completed += it->_share;
        objc_storeWeak(&it->_parent, nil);
    }
    os_unfair_lock_unlock(&tree);
    for (NSUInteger at = 0; at < count; at++)
        for (NSString *key in [keys[at] reverseObjectEnumerator]) [all[at] didChangeValueForKey:key];
}
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)key {
    // These are told by hand.
    static NSSet *own;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        own = [[NSSet alloc] initWithObjects:@"fractionCompleted", @"completedUnitCount", @"totalUnitCount",
                                             @"finished", @"indeterminate", @"cancelled", @"paused", @"userInfo", nil];
    });
    return ![own containsObject:key] && [super automaticallyNotifiesObserversForKey:key];
}
+ (NSSet *)keyPathsForValuesAffectingLocalizedDescription {
    return [NSSet setWithObjects:@"fractionCompleted", @"userInfo", nil];
}
+ (NSSet *)keyPathsForValuesAffectingLocalizedAdditionalDescription {
    return [NSSet setWithObjects:@"completedUnitCount", @"totalUnitCount", @"userInfo", nil];
}
#define LOCKED(type, expression) \
    os_unfair_lock_lock(&tree); \
    type is = expression; \
    os_unfair_lock_unlock(&tree); \
    return is
- (int64_t)totalUnitCount {
    LOCKED(int64_t, _total);
}
- (int64_t)completedUnitCount {
    LOCKED(int64_t, _completed);
}
- (double)fractionCompleted {
    LOCKED(double, fraction(self));
}
- (BOOL)isIndeterminate {
    LOCKED(BOOL, is_open(_total, _completed));
}
- (BOOL)isFinished {
    LOCKED(BOOL, is_done(_total, _completed));
}
- (void)setTotalUnitCount:(int64_t)count {
    [self _total:count completed:self.completedUnitCount with:nil share:0];
}
- (void)setCompletedUnitCount:(int64_t)count {
    [self _total:self.totalUnitCount completed:count with:nil share:0];
}

#pragma mark Parts

- (void)addChild:(NSProgress *)child withPendingUnitCount:(int64_t)share {
    NSProgress *parent = objc_loadWeakRetained(&child->_parent);
    CHECK(child && child != self, "there is no part");
    CHECK(![parent autorelease], "the part is one of another progress");
    [self _total:self.totalUnitCount completed:self.completedUnitCount with:child share:share];
    if (self.cancelled) [child cancel];
    if (self.paused) [child pause];
}
- (void)becomeCurrentWithPendingUnitCount:(int64_t)share {
    __NSCurrentProgress *one = [__NSCurrentProgress new];
    one->_progress = [self retain];
    one->_share = share;
    [currents() addObject:one];
    [one release];
}
- (void)resignCurrent {
    __NSCurrentProgress *last = [[currents().lastObject retain] autorelease];
    CHECK(last && last->_progress == self, "it is not the current progress");
    [currents() removeLastObject];
    // Nobody took the share, so the work is done without a word of how far it was.
    if (!last->_isGiven) self.completedUnitCount += last->_share;
}
- (void)performAsCurrentWithPendingUnitCount:(int64_t)share usingBlock:(void (^)(void))work {
    [self becomeCurrentWithPendingUnitCount:share];
    @try {
        work();
    } @finally { [self resignCurrent]; }
}

#pragma mark Cancelling and pausing

// Sets one of the two, here and in the parts, and calls what is to be called.
- (void)_set:(BOOL *)which to:(BOOL)value key:(NSString *)key calling:(void (^__strong *)(void))handler {
    ptrdiff_t place = (char *)which - (char *)self, block = (char *)handler - (char *)self;
    [self willChangeValueForKey:key];
    os_unfair_lock_lock(&tree);
    BOOL changes = *which != value;
    *which = value;
    void (^call)(void) = [[*handler retain] autorelease];
    NSArray<NSProgress *> *parts = [NSArray arrayWithArray:_parts];
    os_unfair_lock_unlock(&tree);
    [self didChangeValueForKey:key];
    if (changes && call) call();
    for (NSProgress *part in parts) {
        [part _set:(BOOL *)((char *)part + place)
                 to:value
                key:key
            calling:(void (^__strong *)(void))(void *)((char *)part + block)];
    }
}
- (void)cancel {
    [self _set:&_cancelled to:YES key:@"cancelled" calling:&_onCancel];
}
- (void)pause {
    [self _set:&_paused to:YES key:@"paused" calling:&_onPause];
}
- (void)resume {
    [self _set:&_paused to:NO key:@"paused" calling:&_onResume];
}
- (BOOL)isCancelled {
    LOCKED(BOOL, _cancelled);
}
- (BOOL)isPaused {
    LOCKED(BOOL, _paused);
}
// A handler that comes when it has already happened is called at once.
#define HANDLER(name, Name, place, late) \
    -(void (^)(void))name { \
        LOCKED(id, [[place retain] autorelease]); \
    } \
    -(void)set##Name : (void (^)(void))handler { \
        handler = [handler copy]; \
        os_unfair_lock_lock(&tree); \
        id old = place; \
        place = handler; \
        BOOL is = late; \
        os_unfair_lock_unlock(&tree); \
        [old release]; \
        if (is && handler) handler(); \
    }
HANDLER(cancellationHandler, CancellationHandler, _onCancel, _cancelled)
HANDLER(pausingHandler, PausingHandler, _onPause, _paused)
HANDLER(resumingHandler, ResumingHandler, _onResume, NO)
@synthesize cancellable = _cancellable, pausable = _pausable;

#pragma mark What it is about

- (NSDictionary *)userInfo {
    @synchronized(self) {
        return [[_info copy] autorelease];
    }
}
- (void)setUserInfoObject:(id)object forKey:(NSProgressUserInfoKey)key {
    [self willChangeValueForKey:@"userInfo"];
    @synchronized(self) {
        if (object) {
            _info[key] = object;
        } else {
            [_info removeObjectForKey:key];
        }
    }
    [self didChangeValueForKey:@"userInfo"];
}
- (id)_about:(NSString *)key {
    @synchronized(self) {
        return [[_info[key] retain] autorelease];
    }
}
#define ABOUT(type, name, Name, key) \
    +(NSSet *)keyPathsForValuesAffecting##Name { \
        return [NSSet setWithObject:@"userInfo"]; \
    } \
    -(type)name { \
        return [self _about:key]; \
    } \
    -(void)set##Name : (type)value { \
        [self setUserInfoObject:[[value copy] autorelease] forKey:key]; \
    }
// clang-format off
ABOUT(NSProgressKind, kind, Kind, @"NSProgressKind")
ABOUT(NSNumber *, estimatedTimeRemaining, EstimatedTimeRemaining, NSProgressEstimatedTimeRemainingKey)
ABOUT(NSNumber *, throughput, Throughput, NSProgressThroughputKey)
ABOUT(NSProgressFileOperationKind, fileOperationKind, FileOperationKind, NSProgressFileOperationKindKey)
ABOUT(NSURL *, fileURL, FileURL, NSProgressFileURLKey)
ABOUT(NSNumber *, fileTotalCount, FileTotalCount, NSProgressFileTotalCountKey)
ABOUT(NSNumber *, fileCompletedCount, FileCompletedCount, NSProgressFileCompletedCountKey)
// clang-format on

// What is done to files, as the first word of a line. Other kinds of work have none.
static NSString *doing(NSString *kind) {
    static NSDictionary *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [@{
            NSProgressFileOperationKindDownloading : @"Downloading",
            NSProgressFileOperationKindDecompressingAfterDownloading : @"Decompressing",
            NSProgressFileOperationKindReceiving : @"Receiving",
            NSProgressFileOperationKindCopying : @"Copying",
            NSProgressFileOperationKindUploading : @"Uploading",
            NSProgressFileOperationKindDuplicating : @"Duplicating",
        } retain];
    });
    return kind ? names[kind] : nil;
}
- (NSString *)localizedDescription {
    @synchronized(self) {
        if (_description) return [[_description retain] autorelease];
    }
    BOOL isFile = [self.kind isEqual:NSProgressKindFile];
    NSString *verb = isFile ? doing(self.fileOperationKind) ?: @"Processing" : nil;
    if (verb) {
        NSNumber *files = self.fileTotalCount;
        NSString *name = self.fileURL.lastPathComponent;
        if (files && files.integerValue != 1) return [NSString stringWithFormat:@"%@ %@ files…", verb, files];
        return name ? [NSString stringWithFormat:@"%@ “%@”…", verb, name] : [verb stringByAppendingString:@"…"];
    }
    if (self.indeterminate) return @"";
    return [[NSNumberFormatter localizedStringFromNumber:@(floor(self.fractionCompleted * 100) / 100)
                                             numberStyle:NSNumberFormatterPercentStyle]
        stringByAppendingString:@" completed"];
}
- (NSString *)localizedAdditionalDescription {
    @synchronized(self) {
        if (_additional) return [[_additional retain] autorelease];
    }
    if (self.indeterminate) return @"";
    int64_t completed = self.completedUnitCount, total = self.totalUnitCount;
    if (![self.kind isEqual:NSProgressKindFile]) {
        return [NSString stringWithFormat:@"%@ of %@",
                                          [NSNumberFormatter localizedStringFromNumber:@(completed)
                                                                           numberStyle:NSNumberFormatterDecimalStyle],
                                          [NSNumberFormatter localizedStringFromNumber:@(total)
                                                                           numberStyle:NSNumberFormatterDecimalStyle]];
    }
    NSMutableString *text = [NSMutableString
        stringWithFormat:@"%@ of %@",
                         [NSByteCountFormatter stringFromByteCount:completed
                                                        countStyle:NSByteCountFormatterCountStyleFile],
                         [NSByteCountFormatter stringFromByteCount:total
                                                        countStyle:NSByteCountFormatterCountStyleFile]];
    NSNumber *speed = self.throughput, *rest = self.estimatedTimeRemaining;
    if (speed) {
        [text appendFormat:@" (%@/sec)", [NSByteCountFormatter stringFromByteCount:speed.longLongValue
                                                                        countStyle:NSByteCountFormatterCountStyleFile]];
    }
    if (rest) {
        NSDateComponentsFormatter *formatter = [[NSDateComponentsFormatter new] autorelease];
        formatter.unitsStyle = NSDateComponentsFormatterUnitsStyleFull;
        formatter.maximumUnitCount = 1;
        NSString *time = [formatter stringFromTimeInterval:MAX(rest.doubleValue, 1)];
        if (time) [text appendFormat:@", about %@ remaining", time];
    }
    return text;
}
#define TEXT(Name, place) \
    -(void)set##Name : (NSString *)text { \
        @synchronized(self) { \
            [place autorelease]; \
            place = [text copy]; \
        } \
    }
TEXT(LocalizedDescription, _description)
TEXT(LocalizedAdditionalDescription, _additional)

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %p: %lld of %lld, %g%s>", [self class], self, self.completedUnitCount,
                                      self.totalUnitCount, self.fractionCompleted, self.cancelled ? ", cancelled" : ""];
}
@end
