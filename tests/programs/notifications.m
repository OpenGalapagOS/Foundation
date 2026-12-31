// SPDX-License-Identifier: Apache-2.0
// What one part of a program tells others by the name of what happened.
#import <Foundation/Foundation.h>
#include <bench.h>

static NSMutableString *heard;
static NSNotificationCenter *center;
static BOOL is(NSString *wanted) {
	BOOL same = [heard isEqual:wanted];
	if (!same) printf("heard %s, not %s\n", [heard UTF8String], [wanted UTF8String]);
	[heard setString:@""];
	return same;
}

@interface Ear : NSObject
@property (copy) NSString *name;
@property (copy) void (^then)(void);
@end
@implementation Ear
- (void)hear:(NSNotification *)notification {
	[heard appendFormat:@"%@:%@%@ ", _name, [notification name], [notification userInfo][@"more"] ?: @""];
	if (_then) _then();
}
- (void)dealloc { [center removeObserver:self]; }
@end

static void called(CFNotificationCenterRef its, void *observer, CFStringRef name, const void *object, CFDictionaryRef info) {
	CHECK(its == (__bridge void *)center);
	[heard appendFormat:@"%s:%@%@ ", (char *)observer, name, [(__bridge NSDictionary *)info objectForKey:@"more"] ?: @""];
}

static void notification(void) {
	NSNotification *one = [NSNotification notificationWithName:@"One" object:heard userInfo:@{@"a": @1}];
	CHECK([[one name] isEqual:@"One"] && [one object] == heard && [[one userInfo][@"a"] isEqual:@1]);
	CHECK([[one copy] isEqual:one] && ![one isEqual:[NSNotification notificationWithName:@"One" object:nil]]);
	NSString *thrown = nil;
	@try {
		(void)[NSNotification notificationWithName:(id)nil object:nil];
	} @catch (NSException *exception) { thrown = [exception name]; }
	CHECK([thrown isEqual:NSInvalidArgumentException]);
}

int bench_main(void) {
	@autoreleasepool {
		heard = [NSMutableString new];
		center = [NSNotificationCenter defaultCenter];
		notification();

		// Each hears of the names and the objects that it asked for, in the order that they asked in.
		NSObject *here = [NSObject new], *there = [NSObject new];
		Ear *any = [Ear new], *a = [Ear new], *of = [Ear new];
		any.name = @"any", a.name = @"a", of.name = @"of";
		[center addObserver:any selector:@selector(hear:) name:nil object:nil];
		[center addObserver:a selector:@selector(hear:) name:@"A" object:nil];
		[center addObserver:of selector:@selector(hear:) name:nil object:here];
		[center postNotificationName:@"A" object:nil];
		CHECK(is(@"any:A a:A "));
		[center postNotificationName:@"A" object:here userInfo:@{@"more": @"!"}];
		CHECK(is(@"any:A! a:A! of:A! "));
		[center postNotificationName:@"B" object:there];
		CHECK(is(@"any:B "));
		[center addObserver:a selector:@selector(hear:) name:@"B" object:there];
		[center removeObserver:a name:@"A" object:nil];
		[center removeObserver:any];
		[center postNotificationName:@"A" object:there];
		[center postNotificationName:@"B" object:there];
		[center postNotificationName:@"B" object:here];
		CHECK(is(@"a:B of:B "));

		// One that is taken away by another before its turn hears no more, and one that goes away takes itself out.
		__unsafe_unretained Ear *it = of;
		a.then = ^{ [center removeObserver:it]; };
		[center removeObserver:of];
		[center addObserver:of selector:@selector(hear:) name:@"B" object:nil];
		[center postNotificationName:@"B" object:there];
		CHECK(is(@"a:B "));
		@autoreleasepool { a = nil; }
		[center postNotificationName:@"B" object:there];
		CHECK(is(@""));

		// Blocks.
		__weak id weak;
		@autoreleasepool {
			id token = [center addObserverForName:@"C" object:nil queue:nil usingBlock:^(NSNotification *one) {
				[heard appendFormat:@"block:%@ ", [one name]];
				if ([one object]) [NSException raise:NSGenericException format:@"out"];
			}];
			weak = token;
		}
		[center postNotificationName:@"C" object:nil];
		CHECK(weak && is(@"block:C "));
		NSString *thrown = nil;
		@autoreleasepool {
			@try { [center postNotificationName:@"C" object:here]; } @catch (NSException *exception) { thrown = [exception name]; }
			CHECK([thrown isEqual:NSGenericException] && is(@"block:C "));
			[center removeObserver:weak];
		}
		[center postNotificationName:@"C" object:nil];
		CHECK(is(@"") && !weak);

		// CoreFoundation's functions and the class tell the same ones.
		CFNotificationCenterRef local = CFNotificationCenterGetLocalCenter();
		CHECK(CFGetTypeID(local) == CFNotificationCenterGetTypeID());
		CFNotificationCenterAddObserver(local, "cf", called, CFSTR("D"), NULL, 0);
		CFNotificationCenterAddObserver(local, "cf", called, CFSTR("E"), (__bridge void *)here, 0);
		[center addObserver:any selector:@selector(hear:) name:@"D" object:nil];
		[center postNotificationName:@"D" object:here userInfo:@{@"more": @"?"}];
		CFNotificationCenterPostNotification(local, CFSTR("D"), NULL, (__bridge void *)@{@"more": @"+"}, true);
		CFNotificationCenterPostNotification(local, CFSTR("E"), (__bridge void *)here, NULL, true);
		CHECK(is(@"cf:D? any:D? cf:D+ any:D+ cf:E "));
		CFNotificationCenterRemoveObserver(local, "cf", CFSTR("D"), NULL);
		[center postNotificationName:@"D" object:nil];
		CFNotificationCenterRemoveEveryObserver(local, "cf");
		[center postNotificationName:@"E" object:here];
		CHECK(is(@"any:D "));

		// A center of its own knows nothing of the other.
		NSNotificationCenter *own = [NSNotificationCenter new];
		[own addObserver:any selector:@selector(hear:) name:@"D" object:nil];
		[own postNotificationName:@"D" object:nil];
		CHECK(is(@"any:D "));
	}
	return bench_wrong;
}
