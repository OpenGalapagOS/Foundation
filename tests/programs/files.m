// SPDX-License-Identifier: Apache-2.0
// Files and folders: read, written, made, copied, moved and removed, and what is said of them.
#import <Foundation/Foundation.h>
#include <bench.h>
#include <sys/stat.h>
#include <unistd.h>

#define IS(string, wanted) \
	do { \
		NSString *is = [NSString stringWithFormat:@"%@", (string)]; \
		if (![is isEqual:(wanted)]) { \
			printf("line %d: %s is not %s\n", __LINE__, [is UTF8String], [(wanted) UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)
#define FAILS(expression, number) \
	do { \
		NSError *error = nil; \
		CHECK(!(expression)); \
		if ([error code] != (number) || ![[error domain] isEqual:NSCocoaErrorDomain]) { \
			printf("line %d: %s\n", __LINE__, [[error description] UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)
#define WORKS(expression) \
	do { \
		NSError *error = nil; \
		if (!(expression)) { \
			printf("line %d: %s\n", __LINE__, [[error description] UTF8String]); \
			bench_wrong++; \
		} \
	} while (0)

static NSFileManager *files;
static NSString *at(NSString *name) { return [@"/tmp/birds" stringByAppendingPathComponent:name]; }
static NSURL *url(NSString *name) { return [NSURL fileURLWithPath:at(name)]; }
static NSString *sorted(NSArray *names) {
	return [[names sortedArrayUsingSelector:@selector(compare:)] componentsJoinedByString:@" "];
}
static void put(NSString *name, NSString *text) {
	WORKS([text writeToFile:at(name) atomically:NO encoding:NSUTF8StringEncoding error:&error]);
}

static void contents(void) {
	NSData *data = [@"wing" dataUsingEncoding:NSUTF8StringEncoding];
	WORKS([data writeToFile:at(@"a") options:0 error:&error]);
	CHECK([[NSData dataWithContentsOfFile:at(@"a")] isEqual:data]);
	WORKS([data writeToURL:url(@"a") options:NSDataWritingAtomic error:&error]);
	IS(sorted([files contentsOfDirectoryAtPath:at(@"") error:NULL]), @"a");
	FAILS([data writeToFile:at(@"a") options:NSDataWritingWithoutOverwriting error:&error], NSFileWriteFileExistsError);
	FAILS([data writeToFile:at(@"none/a") options:NSDataWritingAtomic error:&error], NSFileNoSuchFileError);
	FAILS([NSData dataWithContentsOfFile:at(@"none") options:0 error:&error], NSFileReadNoSuchFileError);
	FAILS([NSData dataWithContentsOfURL:[NSURL URLWithString:@"x:y"] options:0 error:&error], NSFileReadUnsupportedSchemeError);
	NSError *error = nil;
	[NSData dataWithContentsOfFile:at(@"none") options:0 error:&error];
	IS([error userInfo][NSFilePathErrorKey], at(@"none"));
	CHECK([[error userInfo][NSUnderlyingErrorKey] code] == ENOENT);
	CHECK(![NSData dataWithContentsOfFile:at(@"none")]);

	// Writing in one step keeps the permissions, and the link that leads to the file.
	CHECK(!chmod("/tmp/birds/a", 0640) && !symlink("a", "/tmp/birds/link"));
	WORKS([[NSMutableData dataWithLength:100000] writeToFile:at(@"link") options:NSDataWritingAtomic error:&error]);
	struct stat its;
	CHECK(!lstat("/tmp/birds/link", &its) && S_ISLNK(its.st_mode));
	CHECK(!stat("/tmp/birds/a", &its) && its.st_size == 100000 && (its.st_mode & 0777) == 0640);
	NSData *mapped = [NSData dataWithContentsOfFile:at(@"a") options:NSDataReadingMappedAlways error:NULL];
	CHECK([mapped length] == 100000);

	// Text in the encoding that is asked for, or that the file shows.
	WORKS([@"새 Finch" writeToFile:at(@"text") atomically:YES encoding:NSUTF16StringEncoding error:&error]);
	NSStringEncoding used = 0;
	IS([NSString stringWithContentsOfFile:at(@"text") usedEncoding:&used error:NULL], @"새 Finch");
	CHECK(used == NSUTF16StringEncoding);
	IS([NSMutableString stringWithContentsOfURL:url(@"text") encoding:NSUTF16StringEncoding error:NULL], @"새 Finch");
	FAILS([@"새" writeToFile:at(@"text") atomically:NO encoding:NSISOLatin1StringEncoding error:&error],
		NSFileWriteInapplicableStringEncodingError);
	[[NSData dataWithBytes:"\xff\xc0" length:2] writeToFile:at(@"text") atomically:NO];
	FAILS([NSString stringWithContentsOfFile:at(@"text") encoding:NSUTF8StringEncoding error:&error],
		NSFileReadInapplicableStringEncodingError);

	NSDictionary *nest = @{@"eggs": @[@1, @2.5, @YES], @"when": [NSDate dateWithTimeIntervalSinceReferenceDate:86400], @"in": @{@"a": data}};
	WORKS([nest writeToURL:url(@"list") error:&error]);
	CHECK([[NSDictionary dictionaryWithContentsOfFile:at(@"list")] isEqual:nest]);
	CHECK(![NSArray arrayWithContentsOfFile:at(@"list")]);
	NSMutableDictionary *more = [NSMutableDictionary dictionaryWithContentsOfFile:at(@"list")];
	more[@"in"] = nil;
	CHECK([more count] == 2);
	CHECK([@[@"a"] writeToFile:at(@"list") atomically:YES] && [[NSArray arrayWithContentsOfURL:url(@"list")] isEqual:@[@"a"]]);
	CHECK(![@[[NSObject new]] writeToFile:at(@"list") atomically:YES]);
	FAILS([NSArray arrayWithContentsOfURL:url(@"none") error:&error], NSFileReadNoSuchFileError);
}

// Says no to some, and keeps what it was asked.
@interface Keeper : NSObject <NSFileManagerDelegate>
@property (strong) NSMutableArray *asked;
@property (copy) NSString *no;
@property BOOL goes;
@end
@implementation Keeper
- (instancetype)init {
	if ((self = [super init])) _asked = [NSMutableArray new];
	return self;
}
- (BOOL)fileManager:(NSFileManager *)manager shouldCopyItemAtPath:(NSString *)from toPath:(NSString *)to {
	[_asked addObject:[from lastPathComponent]];
	return ![[from lastPathComponent] isEqual:_no];
}
- (BOOL)fileManager:(NSFileManager *)manager shouldRemoveItemAtURL:(NSURL *)from {
	[_asked addObject:[from lastPathComponent]];
	return ![[from lastPathComponent] isEqual:_no];
}
- (BOOL)fileManager:(NSFileManager *)manager shouldProceedAfterError:(NSError *)error copyingItemAtPath:(NSString *)from toPath:(NSString *)to {
	[_asked addObject:@([error code])];
	return _goes;
}
@end

static void folders(void) {
	FAILS([files createDirectoryAtPath:at(@"x/y/z") withIntermediateDirectories:NO attributes:nil error:&error], NSFileNoSuchFileError);
	WORKS([files createDirectoryAtPath:at(@"x/y/z") withIntermediateDirectories:YES attributes:nil error:&error]);
	WORKS([files createDirectoryAtURL:url(@"x/y/z") withIntermediateDirectories:YES attributes:nil error:&error]);
	FAILS([files createDirectoryAtPath:at(@"x") withIntermediateDirectories:NO attributes:nil error:&error], NSFileWriteFileExistsError);
	BOOL folder = NO;
	CHECK([files fileExistsAtPath:at(@"x/y") isDirectory:&folder] && folder && ![files fileExistsAtPath:at(@"q")]);
	put(@"x/one", @"1");
	put(@"x/y/two", @"22");
	put(@"x/y/.dot", @"");
	WORKS([files createSymbolicLinkAtPath:at(@"x/z") withDestinationPath:@"y" error:&error]);
	IS([files destinationOfSymbolicLinkAtPath:at(@"x/z") error:NULL], @"y");
	FAILS([files destinationOfSymbolicLinkAtPath:at(@"x/one") error:&error], NSFileReadUnknownError);
	IS(sorted([files contentsOfDirectoryAtPath:at(@"x") error:NULL]), @"one y z");
	IS(sorted([files subpathsOfDirectoryAtPath:at(@"x") error:NULL]), @"one y y/.dot y/two y/z z");
	FAILS([files contentsOfDirectoryAtPath:at(@"q") error:&error], NSFileReadNoSuchFileError);
	CHECK(![files enumeratorAtPath:at(@"q")] && ![files subpathsAtPath:at(@"q")]);

	// Walking through, without going into one, and coming out of each again.
	NSDirectoryEnumerator *walk = [files enumeratorAtPath:at(@"x")];
	NSMutableArray *seen = [NSMutableArray array];
	for (NSString *one in walk) {
		[seen addObject:one];
		if ([one isEqual:@"y"]) {
			IS([walk fileAttributes][NSFileType], NSFileTypeDirectory);
			CHECK([walk level] == 1);
			[walk skipDescendants];
		}
	}
	IS(sorted(seen), @"one y z");
	seen = [NSMutableArray array];
	walk = [files enumeratorAtURL:url(@"x") includingPropertiesForKeys:@[NSURLNameKey]
		options:NSDirectoryEnumerationSkipsHiddenFiles | NSDirectoryEnumerationIncludesDirectoriesPostOrder errorHandler:nil];
	for (NSURL *one in walk)
		if ([[one lastPathComponent] isEqual:@"y"] || [walk level] == 2)
			[seen addObject:[NSString stringWithFormat:@"%@%lu%d", [one lastPathComponent], [walk level], [walk isEnumeratingDirectoryPostOrder]]];
	CHECK([seen count] == 5 && [seen containsObject:@"two20"] && [seen containsObject:@"z21"]);
	IS(seen[0], @"y10");
	IS([seen lastObject], @"y11");
	NSArray *urls = [files contentsOfDirectoryAtURL:url(@"x/y") includingPropertiesForKeys:nil options:NSDirectoryEnumerationProducesRelativePathURLs error:NULL];
	CHECK([urls count] == 3 && ![[urls valueForKey:@"relativePath"] containsObject:at(@"x/y/two")]);
	__block int errors = 0;
	walk = [files enumeratorAtURL:url(@"q") includingPropertiesForKeys:nil options:0 errorHandler:^BOOL(NSURL *its, NSError *error) {
		errors++;
		return YES;
	}];
	CHECK(![walk nextObject] && errors == 1);

	// Copies.
	WORKS([files copyItemAtPath:at(@"x") toPath:at(@"copy") error:&error]);
	CHECK([files contentsEqualAtPath:at(@"x") andPath:at(@"copy")]);
	IS([files destinationOfSymbolicLinkAtPath:at(@"copy/z") error:NULL], @"y");
	put(@"copy/y/two", @"23");
	CHECK(![files contentsEqualAtPath:at(@"x") andPath:at(@"copy")]);
	FAILS([files copyItemAtPath:at(@"x") toPath:at(@"copy") error:&error], NSFileWriteFileExistsError);
	FAILS([files copyItemAtPath:at(@"x/one") toPath:at(@"copy/one") error:&error], NSFileWriteFileExistsError);
	FAILS([files copyItemAtPath:at(@"x") toPath:at(@"x/y/x") error:&error], NSFileWriteUnknownError);
	FAILS([files copyItemAtURL:url(@"q") toURL:url(@"r") error:&error], NSFileNoSuchFileError);
	WORKS([files removeItemAtURL:url(@"copy") error:&error]);
	CHECK(![files fileExistsAtPath:at(@"copy")] && [files fileExistsAtPath:at(@"x/y/two")]);

	Keeper *keeper = [Keeper new];
	NSFileManager *own = [NSFileManager new];
	own.delegate = keeper;
	keeper.no = @"y";
	WORKS([own copyItemAtPath:at(@"x") toPath:at(@"copy") error:&error]);
	IS(sorted([keeper.asked valueForKey:@"description"]), @"one x y z");
	IS(sorted([files subpathsAtPath:at(@"copy")]), @"one z");
	[keeper.asked removeAllObjects];
	keeper.goes = YES;
	keeper.no = nil;
	WORKS([own copyItemAtPath:at(@"x") toPath:at(@"copy") error:&error]);
	CHECK([files fileExistsAtPath:at(@"copy/y/two")] && [keeper.asked containsObject:@516]);
	[keeper.asked removeAllObjects];
	keeper.no = @"two";
	WORKS([own removeItemAtURL:url(@"copy") error:&error]);
	IS(sorted([files subpathsAtPath:at(@"copy")]), @"y y/two");

	// Moves and links.
	FAILS([files moveItemAtPath:at(@"copy/y/two") toPath:at(@"x/one") error:&error], NSFileWriteFileExistsError);
	WORKS([files moveItemAtPath:at(@"copy/y/two") toPath:at(@"x/three") error:&error]);
	WORKS([files moveItemAtURL:url(@"copy") toURL:url(@"moved") error:&error]);
	CHECK([files fileExistsAtPath:at(@"moved/y")] && ![files fileExistsAtPath:at(@"copy")]);
	WORKS([files linkItemAtPath:at(@"x/one") toPath:at(@"linked") error:&error]);
	IS([files attributesOfItemAtPath:at(@"linked") error:NULL][NSFileReferenceCount], @"2");
	FAILS([files removeItemAtPath:at(@"q") error:&error], NSFileNoSuchFileError);

	// One item takes the place of another.
	put(@"old", @"old");
	put(@"new", @"new");
	NSURL *result = nil;
	WORKS([files replaceItemAtURL:url(@"old") withItemAtURL:url(@"new") backupItemName:@"kept"
		options:NSFileManagerItemReplacementWithoutDeletingBackupItem resultingItemURL:&result error:&error]);
	IS([NSString stringWithContentsOfURL:result encoding:NSUTF8StringEncoding error:NULL], @"new");
	IS([NSString stringWithContentsOfURL:url(@"kept") encoding:NSUTF8StringEncoding error:NULL], @"old");
	CHECK(![files fileExistsAtPath:at(@"new")]);
	NSURL *place = [files URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask appropriateForURL:url(@"old") create:YES error:NULL];
	CHECK([place checkResourceIsReachableAndReturnError:NULL]);
	[files removeItemAtURL:place error:NULL];
	NSURLRelationship how = 9;
	CHECK([files getRelationship:&how ofDirectoryAtURL:url(@"x") toItemAtURL:url(@"x/y/two") error:NULL] && how == NSURLRelationshipContains);
	CHECK([files getRelationship:&how ofDirectoryAtURL:url(@"x/y") toItemAtURL:url(@"x") error:NULL] && how == NSURLRelationshipOther);
	CHECK([files getRelationship:&how ofDirectoryAtURL:url(@"x") toItemAtURL:url(@"x/y/..") error:NULL] && how == NSURLRelationshipSame);
}

static void attributes(void) {
	NSDate *then = [NSDate dateWithTimeIntervalSince1970:1e9];
	WORKS([files createFileAtPath:at(@"it") contents:[NSData dataWithBytes:"123" length:3] attributes:@{NSFilePosixPermissions: @0600}]);
	WORKS(([files setAttributes:@{NSFileModificationDate: then, NSFilePosixPermissions: @0400} ofItemAtPath:at(@"it") error:&error]));
	NSDictionary *its = [files attributesOfItemAtPath:at(@"it") error:NULL];
	CHECK([its fileSize] == 3 && [its filePosixPermissions] == 0400 && [[its fileModificationDate] isEqual:then]);
	IS([its fileType], NSFileTypeRegular);
	FAILS([files setAttributes:@{} ofItemAtPath:at(@"q") error:&error], NSFileNoSuchFileError);
	FAILS([files attributesOfItemAtPath:at(@"q") error:&error], NSFileReadNoSuchFileError);
	CHECK([[files attributesOfFileSystemForPath:@"/tmp" error:NULL][NSFileSystemSize] unsignedLongLongValue] > 0);
	CHECK([files isReadableFileAtPath:at(@"it")] && [files isDeletableFileAtPath:at(@"it")] && ![files isDeletableFileAtPath:at(@"q")]);

	// The same of URLs, by the names of the properties.
	NSURL *it = url(@"it");
	id value = nil;
	WORKS([it getResourceValue:&value forKey:NSURLFileSizeKey error:&error]);
	IS(value, @"3");
	NSDictionary *some = [it resourceValuesForKeys:@[NSURLNameKey, NSURLIsDirectoryKey, NSURLContentModificationDateKey, NSURLFileResourceTypeKey, NSURLLabelColorKey] error:NULL];
	CHECK([some count] == 4 && [some[NSURLNameKey] isEqual:@"it"] && [some[NSURLIsDirectoryKey] isEqual:@NO]);
	CHECK([some[NSURLContentModificationDateKey] isEqual:then] && [some[NSURLFileResourceTypeKey] isEqual:NSURLFileResourceTypeRegular]);
	FAILS([url(@"q") getResourceValue:&value forKey:NSURLNameKey error:&error], NSFileReadNoSuchFileError);
	CHECK(![url(@"q") checkResourceIsReachableAndReturnError:NULL]);
	[it setTemporaryResourceValue:@"mine" forKey:@"own"];
	CHECK([it getResourceValue:&value forKey:@"own" error:NULL] && [value isEqual:@"mine"]);
	[it removeAllCachedResourceValues];
	CHECK([it getResourceValue:&value forKey:@"own" error:NULL] && !value);
	WORKS([it setResourceValue:[then dateByAddingTimeInterval:10] forKey:NSURLContentModificationDateKey error:&error]);
	CHECK([[[files attributesOfItemAtPath:at(@"it") error:NULL] fileModificationDate] timeIntervalSinceDate:then] == 10);
	WORKS([it setResourceValue:@"that" forKey:NSURLNameKey error:&error]);
	CHECK([files fileExistsAtPath:at(@"that")] && ![files fileExistsAtPath:at(@"it")]);
	[files createDirectoryAtPath:at(@"Finch.app") withIntermediateDirectories:NO attributes:nil error:NULL];
	CHECK([url(@"Finch.app") getResourceValue:&value forKey:NSURLIsPackageKey error:NULL] && [value isEqual:@YES]);
	IS([files displayNameAtPath:at(@"Finch.app")], @"Finch");
	CHECK([[NSURL fileURLWithPath:@"/"] getResourceValue:&value forKey:NSURLIsVolumeKey error:NULL] && [value isEqual:@YES]);
}

int bench_main(void) {
	@autoreleasepool {
		files = [NSFileManager defaultManager];
		WORKS([files createDirectoryAtPath:at(@"") withIntermediateDirectories:NO attributes:nil error:&error]);
		contents();
		folders();
		attributes();
		CHECK([files changeCurrentDirectoryPath:at(@"x")] && [[files currentDirectoryPath] hasSuffix:@"/tmp/birds/x"]);
		CHECK([files fileExistsAtPath:@"y/two"]);
	}
	return bench_wrong;
}
