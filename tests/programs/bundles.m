// SPDX-License-Identifier: Apache-2.0
// Bundles and their resources in the languages of the user, the settings of a program, and what it knows of itself.
#import <Foundation/Foundation.h>
#include <bench.h>
#include <fcntl.h>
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

#define FINCH @"/tmp/Finch.app/Contents/"
static void put(NSString *name, id contents) {
	NSString *path = [FINCH stringByAppendingString:name];
	[[NSFileManager defaultManager] createDirectoryAtPath:[path stringByDeletingLastPathComponent] withIntermediateDirectories:YES attributes:nil error:NULL];
	if ([contents isKindOfClass:[NSString class]]) {
		CHECK([contents writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:NULL]);
	} else {
		CHECK([contents writeToFile:path atomically:NO]);
	}
}

static void bundles(void) {
	put(@"Info.plist", @{@"CFBundleIdentifier": @"org.galapagos.finch", @"CFBundleExecutable": @"Finch", @"CFBundlePackageType": @"APPL",
		@"CFBundleDevelopmentRegion": @"en", @"NSPrincipalClass": @"NSObject", @"CFBundleName": @"Finch"});
	put(@"MacOS/Finch", @"");
	put(@"MacOS/helper", @"");
	put(@"Resources/en.lproj/Localizable.strings", @"\"egg\" = \"Egg\";\n\"only\" = \"Only %@\";\n");
	put(@"Resources/ko.lproj/Localizable.strings", @"/* a remark */\n\"egg\" = \"알\";\n");
	put(@"Resources/ko.lproj/Other.strings", @"\"egg\" = \"다른 알\";\n");
	put(@"Resources/ko.lproj/InfoPlist.strings", @"\"CFBundleName\" = \"핀치\";\n");
	put(@"Resources/song.txt", @"la");
	put(@"Resources/more/song.txt", @"lala");
	put(@"Resources/more/wing.txt", @"");
	put(@"Resources/en.lproj/note.txt", @"note");
	put(@"Resources/ko.lproj/note.txt", @"쪽지");

	NSBundle *finch = [NSBundle bundleWithPath:@"/tmp/Finch.app"];
	CHECK(finch && finch == [NSBundle bundleWithURL:[NSURL fileURLWithPath:@"/tmp/Finch.app"]]);
	CHECK(![NSBundle bundleWithPath:@"/tmp/none.app"] && ![[NSBundle alloc] initWithPath:(id)nil]);
	IS([finch bundleIdentifier], @"org.galapagos.finch");
	IS([finch bundlePath], @"/tmp/Finch.app");
	IS([finch executablePath], FINCH @"MacOS/Finch");
	IS([finch resourcePath], FINCH @"Resources");
	IS([finch pathForAuxiliaryExecutable:@"helper"], FINCH @"MacOS/helper");
	IS([finch builtInPlugInsPath], FINCH @"PlugIns");
	IS([finch privateFrameworksPath], FINCH @"Frameworks");
	CHECK([NSBundle bundleWithIdentifier:@"org.galapagos.finch"] == finch && [[NSBundle allBundles] containsObject:finch]);
	IS([finch objectForInfoDictionaryKey:@"CFBundleExecutable"], @"Finch");
	IS([finch developmentLocalization], @"en");

	// The language of the user comes first, then the one the bundle was made in.
	NSString *language = [[finch preferredLocalizations] firstObject];
	CHECK([[NSSet setWithArray:[finch localizations]] isEqual:([NSSet setWithObjects:@"en", @"ko", nil])]);
	IS(language, @"ko");
	IS([finch localizedStringForKey:@"egg" value:nil table:nil], @"알");
	IS([finch localizedStringForKey:@"egg" value:nil table:@"Other"], @"다른 알");
	IS([finch localizedStringForKey:@"none" value:nil table:nil], @"none");
	IS([finch localizedStringForKey:@"none" value:@"else" table:nil], @"else");
	IS(NSLocalizedStringFromTableInBundle(@"egg", nil, finch, @""), @"알");
	IS([finch objectForInfoDictionaryKey:@"CFBundleName"], @"핀치");
	IS([finch pathForResource:@"song" ofType:@"txt"], FINCH @"Resources/song.txt");
	IS([finch pathForResource:@"song.txt" ofType:nil], FINCH @"Resources/song.txt");
	IS([finch pathForResource:@"song" ofType:@"txt" inDirectory:@"more"], FINCH @"Resources/more/song.txt");
	IS([finch pathForResource:@"note" ofType:@"txt"], FINCH @"Resources/ko.lproj/note.txt");
	IS([finch pathForResource:@"note" ofType:@"txt" inDirectory:nil forLocalization:@"en"], FINCH @"Resources/en.lproj/note.txt");
	CHECK(![finch URLForResource:@"none" withExtension:@"txt"]);
	CHECK([[finch URLsForResourcesWithExtension:@"txt" subdirectory:@"more"] count] == 2);
	CHECK([[finch pathsForResourcesOfType:@"txt" inDirectory:nil] count] == 2);
	CHECK([[finch URLForResource:@"song" withExtension:@"txt"] isFileURL]);
	IS(([NSBundle preferredLocalizationsFromArray:@[@"fr", @"de"] forPreferences:@[@"de-AT"]][0]), @"de");

	CHECK([NSBundle mainBundle] == [NSBundle mainBundle] && [[NSBundle mainBundle] bundlePath]);
}

@interface Watcher : NSObject
@property int heard;
@end
@implementation Watcher
- (void)observeValueForKeyPath:(NSString *)path ofObject:(id)object change:(NSDictionary *)change context:(void *)context { _heard++; }
- (void)changed:(NSNotification *)notification { _heard += 10; }
@end

static void defaults(void) {
	NSUserDefaults *its = [NSUserDefaults standardUserDefaults];
	CHECK(its == [NSUserDefaults standardUserDefaults]);
	[its registerDefaults:@{@"wings": @2, @"name": @"none"}];
	CHECK([its integerForKey:@"wings"] == 2 && ![its objectForKey:@"eggs"] && [its integerForKey:@"eggs"] == 0);
	Watcher *watcher = [Watcher new];
	[its addObserver:watcher forKeyPath:@"name" options:0 context:NULL];
	[[NSNotificationCenter defaultCenter] addObserver:watcher selector:@selector(changed:) name:NSUserDefaultsDidChangeNotification object:nil];
	[its setObject:@"Ada" forKey:@"name"];
	CHECK(watcher.heard == 11);
	[its removeObserver:watcher forKeyPath:@"name"];
	[[NSNotificationCenter defaultCenter] removeObserver:watcher];
	IS([its stringForKey:@"name"], @"Ada");
	[its setInteger:7 forKey:@"eggs"];
	[its setBool:YES forKey:@"flies"];
	[its setDouble:2.5 forKey:@"weight"];
	[its setObject:@[@"a", @"b"] forKey:@"songs"];
	CHECK([its integerForKey:@"eggs"] == 7 && [its boolForKey:@"flies"] && [its doubleForKey:@"weight"] == 2.5);
	IS([its stringForKey:@"eggs"], @"7");
	CHECK([[its stringArrayForKey:@"songs"] count] == 2 && ![its dictionaryForKey:@"songs"] && ![its dataForKey:@"name"]);
	[its setObject:@"12" forKey:@"eggs"];
	CHECK([its integerForKey:@"eggs"] == 12);
	[its removeObjectForKey:@"name"];
	IS([its stringForKey:@"name"], @"none");
	IS([its valueForKey:@"wings"], @"2");
	NSString *thrown = nil;
	@try { [its setObject:[NSObject new] forKey:@"no"]; } @catch (NSException *exception) { thrown = [exception name]; }
	IS(thrown, NSInvalidArgumentException);
	CHECK([[its dictionaryRepresentation][@"wings"] isEqual:@2] && [[its dictionaryRepresentation][@"eggs"] isEqual:@"12"]);

	// Another program's, which is a file of its own.
	NSUserDefaults *suite = [[NSUserDefaults alloc] initWithSuiteName:@"org.galapagos.suite"];
	[suite setObject:@"shared" forKey:@"what"];
	CHECK(![its objectForKey:@"what"]);
	IS([its persistentDomainForName:@"org.galapagos.suite"][@"what"], @"shared");
	NSString *file = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Preferences/org.galapagos.suite.plist"];
	IS([NSDictionary dictionaryWithContentsOfFile:file][@"what"], @"shared");
	[its addSuiteNamed:@"org.galapagos.suite"];
	IS([its stringForKey:@"what"], @"shared");
	[its removeSuiteNamed:@"org.galapagos.suite"];
	CHECK(![its objectForKey:@"what"]);
	[its setPersistentDomain:@{@"else": @1} forName:@"org.galapagos.suite"];
	CHECK(![suite objectForKey:@"what"] && [suite integerForKey:@"else"] == 1);
	[its removePersistentDomainForName:@"org.galapagos.suite"];
	CHECK(![its persistentDomainForName:@"org.galapagos.suite"]);
	[its setVolatileDomain:@{@"now": @3} forName:@"mine"];
	CHECK([its integerForKey:@"now"] == 3);
	[its removeVolatileDomainForName:@"mine"];
	CHECK(![its objectForKey:@"now"] && ![[NSUserDefaults alloc] initWithSuiteName:NSGlobalDomain]);
}

static void process(void) {
	NSProcessInfo *its = [NSProcessInfo processInfo];
	CHECK([its processIdentifier] == getpid() && [[its arguments] count] >= 1 && [[its processName] length]);
	CHECK(![[its globallyUniqueString] isEqual:[its globallyUniqueString]]);
	NSOperatingSystemVersion version = [its operatingSystemVersion], later = {version.majorVersion + 1};
	CHECK([its isOperatingSystemAtLeastVersion:version] && ![its isOperatingSystemAtLeastVersion:later]);
	CHECK([its processorCount] >= 1 && [its systemUptime] > 0 && [its environment]);
	__block int ran = 0;
	[its performActivityWithOptions:NSActivityUserInitiated reason:@"to try" usingBlock:^{ ran++; }];
	CHECK(ran == 1);
}

static void handles(void) {
	[[NSFileManager defaultManager] createFileAtPath:@"/tmp/it" contents:nil attributes:nil];
	NSFileHandle *it = [NSFileHandle fileHandleForUpdatingAtPath:@"/tmp/it"];
	[it writeData:[@"0123456789" dataUsingEncoding:NSUTF8StringEncoding]];
	CHECK([it offsetInFile] == 10);
	[it seekToFileOffset:4];
	CHECK([[it readDataOfLength:2] isEqual:[@"45" dataUsingEncoding:NSUTF8StringEncoding]]);
	CHECK([[it readDataToEndOfFile] length] == 4 && [[it availableData] length] == 0);
	[it truncateFileAtOffset:3];
	CHECK([it seekToEndOfFile] == 3 && [[NSData dataWithContentsOfFile:@"/tmp/it"] length] == 3);
	[it closeFile];
	NSString *thrown = nil;
	@try { [it readDataToEndOfFile]; } @catch (NSException *exception) { thrown = [exception name]; }
	IS(thrown, NSFileHandleOperationException);
	NSError *error = nil;
	CHECK(![NSFileHandle fileHandleForReadingFromURL:[NSURL fileURLWithPath:@"/tmp/none"] error:&error] && [error code] == NSFileReadNoSuchFileError);
	CHECK(![NSFileHandle fileHandleForReadingAtPath:@"/tmp/none"]);

	NSPipe *pipe = [NSPipe pipe];
	[[pipe fileHandleForWriting] writeData:[@"through" dataUsingEncoding:NSUTF8StringEncoding]];
	CHECK([[[pipe fileHandleForReading] availableData] length] == 7);
	[[pipe fileHandleForWriting] writeData:[@"all" dataUsingEncoding:NSUTF8StringEncoding]];
	CHECK([[pipe fileHandleForWriting] closeAndReturnError:NULL]);
	CHECK([[[pipe fileHandleForReading] readDataToEndOfFile] length] == 3);
}

int bench_main(void) {
	@autoreleasepool {
		// The program itself has these languages, before anything reads what it is. Without any it would show every bundle in English.
		[[NSFileManager defaultManager] createDirectoryAtPath:@"/ko.lproj" withIntermediateDirectories:NO attributes:nil error:NULL];
		[[NSFileManager defaultManager] createDirectoryAtPath:@"/en.lproj" withIntermediateDirectories:NO attributes:nil error:NULL];
		CFPreferencesSetAppValue(CFSTR("AppleLanguages"), (__bridge void *)@[@"ko-KR", @"en"], kCFPreferencesCurrentApplication);
		handles();
		process();
		bundles();
		defaults();
	}
	return bench_wrong;
}
