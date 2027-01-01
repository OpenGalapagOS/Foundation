// SPDX-License-Identifier: Apache-2.0
// What was done, in groups, and how each is taken back.
#import "threads.h"

NSString *const NSUndoManagerGroupIsDiscardableKey = @"NSUndoManagerGroupIsDiscardableKey";
#define NOTE(name) NSNotificationName const NSUndoManager##name##Notification = @"NSUndoManager" #name "Notification";
// clang-format off
NOTE(Checkpoint)
NOTE(WillUndoChange) NOTE(WillRedoChange)
NOTE(DidUndoChange) NOTE(DidRedoChange)
NOTE(DidOpenUndoGroup) NOTE(WillCloseUndoGroup) NOTE(DidCloseUndoGroup)
    // clang-format on

    // One thing to do, or a group of them.
    @interface __NSUndone : NSObject {
  @public
    id _target; // Nothing keeps it: one that goes takes back what it registered.
    void (^_block)(id);
    NSInvocation *_invocation;
    NSMutableArray<__NSUndone *> *_group;
    __NSUndone *_parent;
    NSString *_name;
    BOOL _isDiscardable;
}
@end
@implementation __NSUndone
- (void)dealloc {
    [_block release];
    [_invocation release];
    [_group release];
    [_name release];
    [super dealloc];
}
- (void)perform {
    // The last that was done is the first to be taken back.
    for (__NSUndone *one in _group.reverseObjectEnumerator) [one perform];
    if (_block) _block(_target);
    if (_invocation) [_invocation invokeWithTarget:_target];
}
- (BOOL)forget:(id)target {
    for (__NSUndone *one in [NSArray arrayWithArray:_group ?: @[]])
        if ([one forget:target]) [_group removeObjectIdenticalTo:one];
    return _group ? !_group.count : _target == target;
}
@end

@interface __NSUndoProxy : NSProxy {
  @public
    NSUndoManager *_manager;
    id _target;
}
@end
@interface NSUndoManager ()
- (void)_register:(__NSUndone *)one;
@end
@implementation __NSUndoProxy
- (NSMethodSignature *)methodSignatureForSelector:(SEL)message {
    return [_target methodSignatureForSelector:message];
}
- (BOOL)respondsToSelector:(SEL)message {
    return [_target respondsToSelector:message];
}
- (void)forwardInvocation:(NSInvocation *)invocation {
    __NSUndone *one = [[__NSUndone new] autorelease];
    one->_target = _target;
    invocation.target = nil;
    [invocation retainArguments];
    one->_invocation = [invocation retain];
    [_manager _register:one];
}
@end

@implementation NSUndoManager {
    NSMutableArray<__NSUndone *> *_undo, *_redo;
    __NSUndone *_open;
    NSUInteger _levels;
    NSInteger _disabled;
    NSArray *_modes;
    __NSUndoProxy *_proxy;
    BOOL _groupsByEvent, _isUndoing, _isRedoing, _isGroupOfEvent;
}
- (instancetype)init {
    if ((self = [super init])) {
        _undo = [NSMutableArray new];
        _redo = [NSMutableArray new];
        _groupsByEvent = YES;
        _modes = [@[ NSDefaultRunLoopMode ] retain];
        _proxy = [__NSUndoProxy alloc];
        _proxy->_manager = self;
    }
    return self;
}
- (void)dealloc {
    [[NSRunLoop currentRunLoop] cancelPerformSelectorsWithTarget:self];
    while (_open) {
        __NSUndone *one = _open;
        _open = one->_parent;
        [one release];
    }
    [_undo release];
    [_redo release];
    [_modes release];
    [_proxy release];
    [super dealloc];
}
- (void)_tell:(NSNotificationName)name info:(NSDictionary *)info {
    [[NSNotificationCenter defaultCenter] postNotificationName:name object:self userInfo:info];
}
- (void)_tell:(NSNotificationName)name {
    [self _tell:name info:nil];
}

- (void)beginUndoGrouping {
    if (!_open && _groupsByEvent && !_isUndoing && !_isRedoing && !_isGroupOfEvent) [self _openForEvent];
    [self _begin];
}
// The group that the next turn of the run loop closes.
- (void)_openForEvent {
    _isGroupOfEvent = YES;
    [[NSRunLoop currentRunLoop] performSelector:@selector(_endOfEvent:)
                                         target:self
                                       argument:nil
                                          order:NSUndoCloseGroupingRunLoopOrdering
                                          modes:_modes];
    [self _begin];
}
- (void)_endOfEvent:(id)nothing {
    if (!_isGroupOfEvent) return;
    _isGroupOfEvent = NO;
    if (_open) [self endUndoGrouping];
}
- (void)_begin {
    [self _tell:NSUndoManagerCheckpointNotification];
    __NSUndone *group = [__NSUndone new];
    group->_group = [NSMutableArray new];
    group->_parent = _open;
    _open = group;
    [self _tell:NSUndoManagerDidOpenUndoGroupNotification];
}
- (void)endUndoGrouping {
    if (!_open) {
        [NSException raise:NSInternalInconsistencyException
                    format:@"endUndoGrouping: NSUndoManager %p is in invalid state, endUndoGrouping called with no"
                            " matching begin",
                           self];
    }
    [self _tell:NSUndoManagerCheckpointNotification];
    NSDictionary *info = _open->_isDiscardable ? @{NSUndoManagerGroupIsDiscardableKey : @YES} : nil;
    [self _tell:NSUndoManagerWillCloseUndoGroupNotification info:info];
    __NSUndone *group = [_open autorelease];
    _open = group->_parent;
    if (!group->_parent) _isGroupOfEvent = NO;
    if (group->_group.count) {
        if (_open) {
            [_open->_group addObject:group];
            if (group->_name && !_open->_name) _open->_name = [group->_name copy];
        } else {
            NSMutableArray *all = _isUndoing ? _redo : _undo;
            [all addObject:group];
            if (_levels && all.count > _levels) [all removeObjectsInRange:NSMakeRange(0, all.count - _levels)];
        }
    }
    [self _tell:NSUndoManagerDidCloseUndoGroupNotification];
}
- (NSInteger)groupingLevel {
    NSInteger level = 0;
    for (__NSUndone *one = _open; one; one = one->_parent) level++;
    return level;
}
- (void)disableUndoRegistration {
    _disabled++;
}
- (void)enableUndoRegistration {
    if (!_disabled) {
        [NSException
             raise:NSInternalInconsistencyException
            format:@"enableUndoRegistration: NSUndoManager %p is in invalid state, enableUndoRegistration called"
                    " with no matching disable",
                   self];
    }
    _disabled--;
}
- (BOOL)isUndoRegistrationEnabled {
    return _disabled == 0;
}
- (BOOL)groupsByEvent {
    return _groupsByEvent;
}
- (void)setGroupsByEvent:(BOOL)groups {
    _groupsByEvent = groups;
}
- (NSUInteger)levelsOfUndo {
    return _levels;
}
- (void)setLevelsOfUndo:(NSUInteger)levels {
    _levels = levels;
    for (NSMutableArray *all in @[ _undo, _redo ])
        if (levels && all.count > levels) [all removeObjectsInRange:NSMakeRange(0, all.count - levels)];
}
- (NSArray *)runLoopModes {
    return _modes;
}
- (void)setRunLoopModes:(NSArray *)modes {
    NSArray *old = _modes;
    _modes = [modes copy];
    [old release];
}

- (void)_register:(__NSUndone *)one {
    if (_disabled) return;
    CHECK(one->_target, "there is no target");
    if (!_open) {
        if (!_groupsByEvent) {
            [NSException raise:NSInternalInconsistencyException
                        format:@"_registerUndoObject:: NSUndoManager %p is in invalid state, must begin a group before"
                                " registering undo",
                               self];
        }
        [self _openForEvent];
    }
    // What is new leaves nothing to be done again.
    if (!_isUndoing && !_isRedoing) [_redo removeAllObjects];
    [_open->_group addObject:one];
}
- (void)registerUndoWithTarget:(id)target selector:(SEL)message object:(id)argument {
    [self registerUndoWithTarget:target handler:^(id its) { SEND(its, message, argument); }];
}
- (void)registerUndoWithTarget:(id)target handler:(void (^)(id))handler {
    CHECK(target && handler, "there is no target or no handler");
    __NSUndone *one = [[__NSUndone new] autorelease];
    one->_target = target;
    one->_block = [handler copy];
    [self _register:one];
}
- (id)prepareWithInvocationTarget:(id)target {
    _proxy->_target = target;
    return _proxy;
}

- (void)undo {
    // An event that is not over is taken back with what it did until now.
    if (_isGroupOfEvent && self.groupingLevel == 1) {
        [[NSRunLoop currentRunLoop] cancelPerformSelector:@selector(_endOfEvent:) target:self argument:nil];
        _isGroupOfEvent = NO;
        [self endUndoGrouping];
    }
    if (_open) {
        [NSException
             raise:NSInternalInconsistencyException
            format:@"undo: NSUndoManager %p is in invalid state, undo was called with too many nested undo groups",
                   self];
    }
    [self undoNestedGroup];
}
- (void)_perform:(NSMutableArray *)all as:(BOOL *)doing {
    __NSUndone *group = [[all.lastObject retain] autorelease];
    [all removeLastObject];
    *doing = YES;
    @try {
        // What the actions register is how they are taken back themselves.
        [self _begin];
        if (group->_name) _open->_name = [group->_name copy];
        _open->_isDiscardable = group->_isDiscardable;
        [group perform];
    } @finally {
        while (_open) [self endUndoGrouping];
        *doing = NO;
    }
}
- (void)undoNestedGroup {
    CHECK(!_isUndoing && !_isRedoing, "an undo or redo is being done");
    [self _tell:NSUndoManagerCheckpointNotification];
    NSMutableArray *all = _open ? _open->_group : _undo;
    if (!all.count) return;
    [self _tell:NSUndoManagerWillUndoChangeNotification];
    if (_open) {
        // Of a group that is open, the last one within it. It can not be done again by itself.
        __NSUndone *last = [[all.lastObject retain] autorelease];
        [all removeLastObject];
        _disabled++;
        @try {
            [last perform];
        } @finally { _disabled--; }
    } else {
        [self _perform:all as:&_isUndoing];
    }
    [self _tell:NSUndoManagerDidUndoChangeNotification];
}
- (void)redo {
    CHECK(!_isUndoing && !_isRedoing, "an undo or redo is being done");
    [self _tell:NSUndoManagerCheckpointNotification];
    if (!_redo.count || _open) return;
    [self _tell:NSUndoManagerWillRedoChangeNotification];
    [self _perform:_redo as:&_isRedoing];
    [self _tell:NSUndoManagerDidRedoChangeNotification];
}
- (BOOL)canUndo {
    return _undo.count || (_open && _open->_group.count);
}
- (BOOL)canRedo {
    [self _tell:NSUndoManagerCheckpointNotification];
    return _redo.count && !_open;
}
- (NSUInteger)undoCount {
    return _undo.count + (_open && _open->_group.count);
}
- (NSUInteger)redoCount {
    return _redo.count;
}
- (BOOL)isUndoing {
    return _isUndoing;
}
- (BOOL)isRedoing {
    return _isRedoing;
}
- (void)removeAllActions {
    [_undo removeAllObjects];
    [_redo removeAllObjects];
    for (__NSUndone *one = _open; one; one = one->_parent) [one->_group removeAllObjects];
}
- (void)removeAllActionsWithTarget:(id)target {
    for (NSMutableArray *all in @[ _undo, _redo ])
        for (__NSUndone *group in [NSArray arrayWithArray:all])
            if ([group forget:target]) [all removeObjectIdenticalTo:group];
    for (__NSUndone *one = _open; one; one = one->_parent) [one forget:target];
}

// The group that is open, or else the last.
- (__NSUndone *)_latest {
    return _open ?: _undo.lastObject;
}
- (void)setActionIsDiscardable:(BOOL)discardable {
    if ([self _latest]) [self _latest]->_isDiscardable = discardable;
}
- (BOOL)undoActionIsDiscardable {
    return [self _latest] && [self _latest]->_isDiscardable;
}
- (BOOL)redoActionIsDiscardable {
    return _redo.count && _redo.lastObject->_isDiscardable;
}
- (void)setActionName:(NSString *)name {
    __NSUndone *group = [self _latest];
    if (!group) return;
    NSString *old = group->_name;
    group->_name = [name copy];
    [old release];
}
- (NSString *)undoActionName {
    return self.canUndo && [self _latest]->_name ? [self _latest]->_name : @"";
}
- (NSString *)redoActionName {
    return _redo.count ? _redo.lastObject->_name ?: @"" : @"";
}
- (NSString *)undoMenuItemTitle {
    return [self undoMenuTitleForUndoActionName:self.undoActionName];
}
- (NSString *)redoMenuItemTitle {
    return [self redoMenuTitleForUndoActionName:self.redoActionName];
}
- (NSString *)undoMenuTitleForUndoActionName:(NSString *)name {
    return name.length ? [NSString stringWithFormat:@"Undo %@", name] : @"Undo";
}
- (NSString *)redoMenuTitleForUndoActionName:(NSString *)name {
    return name.length ? [NSString stringWithFormat:@"Redo %@", name] : @"Redo";
}
@end
