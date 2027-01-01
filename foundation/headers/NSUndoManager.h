// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSNotification.h>
#import <Foundation/NSObjCRuntime.h>
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSString;
NS_ASSUME_NONNULL_BEGIN

static const NSUInteger NSUndoCloseGroupingRunLoopOrdering = 350000;
FOUNDATION_EXPORT NSString *const NSUndoManagerGroupIsDiscardableKey;

@interface NSUndoManager : NSObject
- (void)beginUndoGrouping;
- (void)endUndoGrouping;
@property (readonly) NSInteger groupingLevel;
- (void)disableUndoRegistration;
- (void)enableUndoRegistration;
@property (readonly, getter=isUndoRegistrationEnabled) BOOL undoRegistrationEnabled;
@property BOOL groupsByEvent;
@property NSUInteger levelsOfUndo;
@property (copy) NSArray<NSRunLoopMode> *runLoopModes;
- (void)undo;
- (void)redo;
- (void)undoNestedGroup;
@property (readonly) BOOL canUndo;
@property (readonly) BOOL canRedo;
@property (readonly) NSUInteger undoCount;
@property (readonly) NSUInteger redoCount;
@property (readonly, getter=isUndoing) BOOL undoing;
@property (readonly, getter=isRedoing) BOOL redoing;
- (void)removeAllActions;
- (void)removeAllActionsWithTarget:(id)target;
- (void)registerUndoWithTarget:(id)target selector:(SEL)message object:(nullable id)argument;
- (id)prepareWithInvocationTarget:(id)target;
- (void)registerUndoWithTarget:(id)target handler:(void (^)(id target))handler;
- (void)setActionIsDiscardable:(BOOL)discardable;
@property (readonly) BOOL undoActionIsDiscardable;
@property (readonly) BOOL redoActionIsDiscardable;
@property (readonly, copy) NSString *undoActionName;
@property (readonly, copy) NSString *redoActionName;
- (void)setActionName:(NSString *)name;
@property (readonly, copy) NSString *undoMenuItemTitle;
@property (readonly, copy) NSString *redoMenuItemTitle;
- (NSString *)undoMenuTitleForUndoActionName:(NSString *)name;
- (NSString *)redoMenuTitleForUndoActionName:(NSString *)name;
@end

FOUNDATION_EXPORT NSNotificationName const NSUndoManagerCheckpointNotification;
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerWillUndoChangeNotification;
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerWillRedoChangeNotification;
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerDidUndoChangeNotification;
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerDidRedoChangeNotification;
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerDidOpenUndoGroupNotification;
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerWillCloseUndoGroupNotification;
FOUNDATION_EXPORT NSNotificationName const NSUndoManagerDidCloseUndoGroupNotification;

NS_ASSUME_NONNULL_END
