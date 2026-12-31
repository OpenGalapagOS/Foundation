// SPDX-License-Identifier: Apache-2.0
// Messages kept as objects, passed on to others and given to proxies, with values in every kind of place.
#import <Foundation/Foundation.h>
#include <bench.h>
#include <complex.h>

#define IS(string, wanted) \
	do { \
		NSString *is = (string); \
		if (![is isEqual:(wanted)]) { \
			printf("line %d: %s is not %s\n", __LINE__, [is UTF8String], [(wanted) UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)

typedef struct { char a; short b; } Small;
typedef struct { int a; float b; } Mixed;
typedef struct { double x, y; } Spot;
typedef struct { Spot at, size; } Area;
typedef struct { float a, b, c; } Three;
typedef struct { long a, b, c; } Big;
typedef struct { long a; double b; } Both;
typedef struct { char text[11]; } Text;
typedef union { double d; long l; } Either;

@protocol Speaks <NSObject>
@optional
- (int)notWritten:(double)number;
@end

@interface Finch : NSObject <Speaks>
@property (copy) NSString *name;
@end
@implementation Finch
- (NSString *)numbers:(char)a :(unsigned char)b :(short)c :(int)d :(long)e :(BOOL)f :(float)g :(double)h :(char)i :(short)j
	:(float)k :(int)l
{
	return [NSString stringWithFormat:@"%d %u %d %d %ld %d %.1f %.2f %d %d %.1f %d", a, b, c, d, e, f, g, h, i, j, k, l];
}
- (double)doubles:(double)a :(double)b :(double)c :(double)d :(double)e :(double)f :(double)g :(double)h :(double)i :(float)j
{
	return a + 2 * b + 3 * c + 4 * d + 5 * e + 6 * f + 7 * g + 8 * h + 9 * i + 10 * j;
}
- (Area)rect:(Area)rect by:(Spot)point and:(Area)other
{
	return (Area){{rect.at.x + point.x, rect.at.y + point.y}, {rect.size.x * other.size.x, rect.size.y * other.at.y}};
}
- (Spot)point:(Small)small :(Mixed)mixed :(Three)three
{
	return (Spot){small.a + small.b, mixed.a * mixed.b + three.a + three.b * three.c};
}
- (Big)big:(Big)big and:(Both)both then:(int)last
{
	big.a += both.a;
	big.b += (long)both.b;
	big.c += last;
	return big;
}
- (Both)both:(Either)either :(Text)text { return (Both){either.l + text.text[10], text.text[0]}; }
- (Three)three:(Three)three { return (Three){three.c, three.b, three.a}; }
- (Mixed)mixed:(Mixed)mixed { return (Mixed){(int)mixed.b, (float)mixed.a}; }
- (long double)longer:(long double)number { return number * 2; }
- (float)half:(float)number { return number / 2; }
- (complex double)turned:(complex double)number { return number * I; }
- (__int128)wide:(__int128)number { return number + 1; }
- (signed char)less:(signed char)number { return (signed char)(number - 1); }
- (void)keep:(NSString *__autoreleasing *)place { *place = self.name; }
@end

// Gives each message to another object, through an invocation.
@interface Mirror : NSObject {
@public
	id other;
	int passed;
}
@end
@implementation Mirror
- (NSMethodSignature *)methodSignatureForSelector:(SEL)message { return [other methodSignatureForSelector:message]; }
- (void)forwardInvocation:(NSInvocation *)invocation
{
	passed++;
	[invocation invokeWithTarget:other];
}
@end

// And without one.
@interface Shortcut : NSObject {
@public
	id other;
}
@end
@implementation Shortcut
- (id)forwardingTargetForSelector:(SEL)message { return other; }
@end

@interface Stand : NSProxy {
@public
	id other;
}
@end
@implementation Stand
- (NSMethodSignature *)methodSignatureForSelector:(SEL)message { return [other methodSignatureForSelector:message]; }
- (void)forwardInvocation:(NSInvocation *)invocation { [invocation invokeWithTarget:other]; }
@end

static void all(Finch *finch)
{
	IS(([finch numbers:-1 :200 :-300 :70000 :1l << 40 :YES :1.5f :2.25 :-7 :-8 :3.5f :-9]),
		@"-1 200 -300 70000 1099511627776 1 1.5 2.25 -7 -8 3.5 -9");
	CHECK(([finch doubles:1 :2 :3 :4 :5 :6 :7 :8 :9 :10]) == 385);
	Area rect = [finch rect:(Area){{1, 2}, {3, 4}} by:(Spot){10, 20} and:(Area){{5, 6}, {7, 8}}];
	CHECK(rect.at.x == 11 && rect.at.y == 22 && rect.size.x == 21 && rect.size.y == 24);
	Spot point = [finch point:(Small){1, 2} :(Mixed){3, 1.5f} :(Three){1, 2, 3}];
	CHECK(point.x == 3 && point.y == 11.5);
	Big big = [finch big:(Big){1, 2, 3} and:(Both){10, 20} then:30];
	CHECK(big.a == 11 && big.b == 22 && big.c == 33);
	Both both = [finch both:(Either){.l = 40} :(Text){"0123456789\2"}];
	CHECK(both.a == 42 && both.b == '0');
	Three three = [finch three:(Three){1, 2, 3}];
	CHECK(three.a == 3 && three.b == 2 && three.c == 1);
	Mixed mixed = [finch mixed:(Mixed){4, 5}];
	CHECK(mixed.a == 5 && mixed.b == 4);
	CHECK([finch longer:1.25L] == 2.5L && [finch half:3] == 1.5f);
	CHECK([finch turned:1 + 2 * I] == -2 + I);
	CHECK([finch wide:(__int128)1 << 100] == ((__int128)1 << 100) + 1);
	SAME([finch less:-5], -6);
	NSString *name = nil;
	[finch keep:&name];
	IS(name, @"Darwin");
	finch.name = @"Grant";
	IS(finch.name, @"Grant");
	finch.name = @"Darwin";
}

static NSString *thrown(void (^block)(void))
{
	@try {
		block();
	} @catch (NSException *exception) {
		return exception.name;
	}
	return nil;
}

int bench_main(void)
{
	@autoreleasepool {
		Finch *finch = [[Finch alloc] init];
		finch.name = @"Darwin";
		all(finch);
		Mirror *mirror = [[Mirror alloc] init];
		mirror->other = finch;
		all((Finch *)mirror);
		CHECK(mirror->passed == 17);
		Shortcut *shortcut = [[Shortcut alloc] init];
		shortcut->other = mirror;
		all((Finch *)shortcut);
		Stand *stand = [Stand alloc];
		stand->other = shortcut;
		stand->other = finch;
		all((Finch *)stand);
		CHECK([(Finch *)stand isKindOfClass:[Finch class]] && [stand isProxy] && [stand class] == [Stand class]);
		CHECK([(Finch *)stand respondsToSelector:@selector(less:)] && ![(id)stand respondsToSelector:@selector(count)]);
		__weak Stand *weak = stand;
		CHECK(weak == stand);

		// A string that is another object's.
		mirror->other = @"beak";
		SAME([(NSString *)mirror length], 4);
		IS([(NSString *)mirror stringByAppendingString:@"s"], @"beaks");

		NSMethodSignature *types = [Finch instanceMethodSignatureForSelector:@selector(big:and:then:)];
		SAME(types.numberOfArguments, 5);
		SAME(types.methodReturnLength, sizeof(Big));
		CHECK(!strcmp([types getArgumentTypeAtIndex:4], "i") && !strcmp([types getArgumentTypeAtIndex:0], "@"));
		CHECK([types isEqual:[finch methodSignatureForSelector:@selector(big:and:then:)]]);
		CHECK([finch methodSignatureForSelector:@selector(notWritten:)].numberOfArguments == 3);
		CHECK(![finch methodSignatureForSelector:@selector(count)]);
		CHECK([NSArray methodSignatureForSelector:@selector(array)].numberOfArguments == 2);

		NSInvocation *kept;
		@autoreleasepool {
			kept = [NSInvocation invocationWithMethodSignature:
				[finch methodSignatureForSelector:@selector(setName:)]];
			kept.target = finch;
			kept.selector = @selector(setName:);
			NSString *name = [NSString stringWithFormat:@"%s number %d", "finch", 13];
			[kept setArgument:&name atIndex:2];
			[kept retainArguments];
			name = [NSString stringWithFormat:@"%s number %d", "finch", 14];
			[kept setArgument:&name atIndex:2];
		}
		[kept invoke];
		IS(finch.name, @"finch number 14");
		CHECK(kept.argumentsRetained && kept.selector == @selector(setName:));
		kept.target = nil;
		[kept invoke];

		CHECK([thrown(^{ [(id)finch count]; }) isEqual:NSInvalidArgumentException]);
		CHECK([thrown(^{ [(id)finch notWritten:1]; }) isEqual:NSInvalidArgumentException]);
		CHECK([thrown(^{ [(id)[NSProxy alloc] count]; }) isEqual:NSInvalidArgumentException]);
		// An exception comes back through a message that was passed on.
		mirror->other = @[];
		CHECK([thrown(^{ [(NSArray *)mirror objectAtIndex:3]; }) isEqual:NSRangeException]);
	}
	return bench_wrong;
}
