// SPDX-License-Identifier: Apache-2.0
// Paths and URLs as Foundation has them.
#import <Foundation/Foundation.h>
#include <bench.h>
#include <sys/stat.h>
#include <unistd.h>

#define IS(string, wanted) \
	do { \
		NSString *is = (string); \
		if (![is isEqual:(wanted)]) { \
			printf("line %d: %s is not %s\n", __LINE__, [is UTF8String], [(wanted) UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)

// A program's class with one message of its own.
@interface Page : NSURL
- (NSString *)title;
@end
@implementation Page
- (NSString *)title
{
	return self.lastPathComponent.stringByDeletingPathExtension.capitalizedString;
}
@end

static void paths(void)
{
	static const char *const table[][4] = {
		// a path, its last component, the path without it, its extension
		{"/tmp/scratch.tiff", "scratch.tiff", "/tmp", "tiff"}, {"/tmp/lock/", "lock", "/tmp", ""},
		{"/tmp", "tmp", "/", ""}, {"/", "/", "/", ""}, {"scratch..tiff", "scratch..tiff", "", "tiff"},
		{"scratch///", "scratch", "", ""}, {".tiff", ".tiff", "", ""}, {"", "", "", ""},
		{"a/v1.2 final", "v1.2 final", "a", ""}};
	for (int one = 0; one < 9; one++) {
		NSString *path = @(table[one][0]);
		IS(path.lastPathComponent, @(table[one][1]));
		IS(path.stringByDeletingLastPathComponent, @(table[one][2]));
		IS(path.pathExtension, @(table[one][3]));
	}
	IS([@"/tmp/" stringByAppendingPathComponent:@"/nest//egg/"], @"/tmp/nest/egg");
	IS([@"" stringByAppendingPathComponent:@"egg"], @"egg");
	IS([@"/tmp/scratch.old/" stringByAppendingPathExtension:@"tiff"], @"/tmp/scratch.old.tiff");
	IS(@"scratch..tiff".stringByDeletingPathExtension, @"scratch.");
	IS(@"/a.b/".stringByDeletingPathExtension, @"/a");
	IS([@"/usr//lib/".pathComponents componentsJoinedByString:@","], @"/,usr,lib,/");
	IS([NSString pathWithComponents:(@[@"/", @"usr", @"", @"lib/x"])], @"/usr/lib/x");

	setenv("HOME", "/Users/finch", 1);
	IS(@"~/Music//Reef".stringByExpandingTildeInPath, @"/Users/finch/Music/Reef");
	IS(@"/Users/finch/Music".stringByAbbreviatingWithTildeInPath, @"~/Music");
	IS(@"/Users/finches".stringByAbbreviatingWithTildeInPath, @"/Users/finches");
	IS(NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES)[0],
		@"/Users/finch/Library/Caches");
	IS([NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSAllDomainsMask, NO)
		componentsJoinedByString:@":"], @"~/Library:/Library:/Network/Library:/System/Library");
	setenv("TMPDIR", "/tmp/of", 1);
	IS(NSTemporaryDirectory(), @"/tmp/of/");

	mkdir("/tmp/real", 0755);
	symlink("real", "/tmp/link");
	symlink("round", "/tmp/round");
	IS(@"/tmp/link/../link/./egg".stringByResolvingSymlinksInPath, @"/private/tmp/real/egg");
	IS(@"/tmp/link".stringByStandardizingPath, @"/tmp/real");
	CHECK(@"/tmp/round".stringByResolvingSymlinksInPath != nil);
}

static void urls(void)
{
	NSURL *url = [NSURL URLWithString:@"https://sam:se%20cret@www.example.com:8080/a%20b/c.html?q=1&r=%20#end"];
	IS(url.scheme, @"https");
	IS(url.host, @"www.example.com");
	SAME(url.port.intValue, 8080);
	IS(url.user, @"sam");
	IS(url.path, @"/a b/c.html");
	IS(url.query, @"q=1&r=%20");
	IS(url.fragment, @"end");
	IS(url.lastPathComponent, @"c.html");
	IS(url.pathExtension, @"html");
	IS(url.absoluteString, @"https://sam:se%20cret@www.example.com:8080/a%20b/c.html?q=1&r=%20#end");
	IS(url.resourceSpecifier, @"//sam:se%20cret@www.example.com:8080/a%20b/c.html?q=1&r=%20#end");
	IS(url.URLByDeletingLastPathComponent.absoluteString, @"https://sam:se%20cret@www.example.com:8080/a%20b/?q=1&r=%20#end");
	CHECK([url isKindOfClass:[NSURL class]] && [url class] == [NSURL class] && !url.fileURL && [url copy] == url);

	NSURL *base = [NSURL URLWithString:@"http://example.com/one/two/"];
	NSURL *relative = [NSURL URLWithString:@"../three?x" relativeToURL:base];
	IS(relative.absoluteString, @"http://example.com/one/three?x");
	IS(relative.relativeString, @"../three?x");
	IS(relative.path, @"/one/three");
	IS(relative.host, @"example.com");
	IS(relative.baseURL.absoluteString, base.absoluteString);
	IS(relative.description, @"../three?x -- http://example.com/one/two/");
	IS([base URLByAppendingPathComponent:@"so far"].absoluteString, @"http://example.com/one/two/so%20far");
	IS([base URLByAppendingPathComponent:@"x" isDirectory:YES].absoluteString, @"http://example.com/one/two/x/");
	IS([NSURL URLWithString:@"http://a.com/b/./c/../d"].standardizedURL.absoluteString, @"http://a.com/b/d");
	IS([NSURL URLWithString:@"http://a.com/b"].standardizedURL.absoluteString, @"http://a.com/b");

	IS([NSURL URLWithString:@"http://a.com/갈라?100% #x#y"].absoluteString,
		@"http://a.com/%EA%B0%88%EB%9D%BC?100%25%20#x%23y");
	CHECK(![NSURL URLWithString:@"http://a.com/b c" encodingInvalidCharacters:NO]);
	IS([NSURL URLWithString:@"mailto:sam@example.com"].resourceSpecifier, @"sam@example.com");
	IS([[NSURL alloc] initWithScheme:@"http" host:@"a.com" path:@"/x y"].absoluteString, @"http://a.com/x%20y");
	CHECK([[NSURL URLWithString:@"http://a.com"] isEqual:[NSURL URLWithString:@"http://a.com"]]);

	NSURL *file = [NSURL fileURLWithPath:@"/tmp/real"];
	IS(file.absoluteString, @"file:///tmp/real/");
	IS(file.path, @"/tmp/real");
	CHECK(file.fileURL && file.hasDirectoryPath && !strcmp(file.fileSystemRepresentation, "/tmp/real"));
	IS([file URLByAppendingPathComponent:@"é#.txt"].absoluteString, @"file:///tmp/real/e%CC%81%23.txt");
	IS([file URLByAppendingPathExtension:@"d"].path, @"/tmp/real.d");
	IS([NSURL fileURLWithPath:@"/tmp/link/x"].URLByResolvingSymlinksInPath.path, @"/private/tmp/real/x");

	// An object of a program's class, in CoreFoundation's hands.
	Page *page = [Page URLWithString:@"http://example.com/home.html?x"];
	CHECK([page isKindOfClass:[Page class]]);
	IS(page.title, @"Home");
	IS((__bridge_transfer NSString *)CFURLCopyHostName((__bridge CFURLRef)page), @"example.com");
	IS([NSURL URLWithString:@"next" relativeToURL:page].absoluteString, @"http://example.com/next");
	CHECK([page isEqual:[NSURL URLWithString:@"http://example.com/home.html?x"]]);
	CHECK([[NSURL URLWithString:@"http://example.com/home.html?x"] isEqual:page]);
}

static void components(void)
{
	NSURLComponents *parts = [NSURLComponents componentsWithString:@"https://a.com/p%20q?x=1%262&y&z=#f"];
	IS(parts.path, @"/p q");
	IS(parts.percentEncodedPath, @"/p%20q");
	SAME(parts.queryItems.count, 3);
	IS(parts.queryItems[0].value, @"1&2");
	CHECK(parts.queryItems[1].value == nil && [parts.queryItems[2].value isEqual:@""]);
	IS([parts.string substringWithRange:parts.rangeOfHost], @"a.com");
	SAME(parts.rangeOfPort.location, NSNotFound);
	parts.queryItems = @[[NSURLQueryItem queryItemWithName:@"a b" value:@"c=d"], [NSURLQueryItem queryItemWithName:@"e"
		value:nil]];
	parts.port = @81;
	parts.fragment = nil;
	IS(parts.string, @"https://a.com:81/p%20q?a%20b=c%3Dd&e");
	SAME(parts.URL.port.intValue, 81);
	CHECK([parts isEqual:[parts copy]]);
	NSString *thrown = nil;
	@try {
		parts.scheme = @"1 2";
	} @catch (NSException *exception) {
		thrown = exception.name;
	}
	IS(thrown, NSInvalidArgumentException);
	IS([@"a/b c" stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLPathAllowedCharacterSet]],
		@"a/b%20c");
	IS(@"%EA%B0%88".stringByRemovingPercentEncoding, @"갈");
	CHECK(@"%G".stringByRemovingPercentEncoding == nil);
}

int bench_main(void)
{
	@autoreleasepool {
		paths();
		urls();
		components();
	}
	return bench_wrong;
}
