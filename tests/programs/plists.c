// SPDX-License-Identifier: Apache-2.0
// Property lists, in each form, and addresses.
#include <CoreFoundation/CoreFoundation.h>
#include <bench.h>
#include <string.h>

static const char xml[] =
    "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
    "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">\n"
    "<plist version=\"1.0\">\n<dict>\n"
    "\t<key>array</key>\n\t<array>\n\t\t<integer>-3</integer>\n\t\t<true/>\n\t</array>\n"
    "\t<key>data</key>\n\t<data>\n\taGVsbG8=\n\t</data>\n"
    "\t<key>date</key>\n\t<date>2001-01-02T00:00:00Z</date>\n"
    "\t<key>name</key>\n\t<string>갈라파고스 &amp; 핀치</string>\n"
    "\t<key>real</key>\n\t<real>1.5</real>\n"
    "</dict>\n</plist>\n";

static void url(const char *text, const char *base, const char *wanted)
{
	CFStringRef string = CFStringCreateWithCString(NULL, text, kCFStringEncodingUTF8);
	CFStringRef under = CFStringCreateWithCString(NULL, base, kCFStringEncodingUTF8);
	CFURLRef from = CFURLCreateWithString(NULL, under, NULL), made = CFURLCreateWithString(NULL, string, from);
	CFURLRef whole = CFURLCopyAbsoluteURL(made);
	char is[256] = "";

	CFStringGetCString(CFURLGetString(whole), is, sizeof(is), kCFStringEncodingUTF8);
	if (strcmp(is, wanted)) {
		printf("%s at %s is %s and not %s\n", text, base, is, wanted);
		bench_wrong++;
	}
	CFRelease(string);
	CFRelease(under);
	CFRelease(from);
	CFRelease(made);
	CFRelease(whole);
}

int bench_main(void)
{
	CFDataRef data = CFDataCreate(NULL, (const UInt8 *)xml, sizeof(xml) - 1);
	CFErrorRef error = NULL;
	CFPropertyListFormat form = 0;
	CFDictionaryRef list = CFPropertyListCreateWithData(NULL, data, 0, &form, &error);
	CHECK(list != NULL && error == NULL && form == kCFPropertyListXMLFormat_v1_0);
	if (list == NULL) return bench_wrong;
	SAME(CFDictionaryGetCount(list), 5);
	CHECK(CFEqual(CFDictionaryGetValue(list, CFSTR("name")), CFSTR("갈라파고스 & 핀치")));
	CHECK(CFDateGetAbsoluteTime(CFDictionaryGetValue(list, CFSTR("date"))) == 86400);
	CHECK(CFDataGetLength(CFDictionaryGetValue(list, CFSTR("data"))) == 5);

	CFDataRef again = CFPropertyListCreateData(NULL, list, kCFPropertyListXMLFormat_v1_0, 0, NULL);
	CHECK(CFEqual(again, data));
	CFRelease(again);
	again = CFPropertyListCreateData(NULL, list, kCFPropertyListBinaryFormat_v1_0, 0, NULL);
	CHECK(again != NULL && !memcmp(CFDataGetBytePtr(again), "bplist00", 8));
	CFPropertyListRef back = CFPropertyListCreateWithData(NULL, again, 0, &form, NULL);
	CHECK(back != NULL && CFEqual(back, list) && form == kCFPropertyListBinaryFormat_v1_0);
	if (back != NULL) CFRelease(back);
	CFRelease(again);
	CFRelease(list);
	CFRelease(data);

	data = CFDataCreate(NULL, (const UInt8 *)"{ a = (1, \"b c\"); }", 19);
	list = CFPropertyListCreateWithData(NULL, data, 0, &form, NULL);
	CHECK(list != NULL && form == kCFPropertyListOpenStepFormat);
	CHECK(list != NULL && CFArrayGetCount(CFDictionaryGetValue(list, CFSTR("a"))) == 2);
	if (list != NULL) CFRelease(list);
	CFRelease(data);
	data = CFDataCreate(NULL, (const UInt8 *)"<plist><dict><key>a</key></dict></plist>", 40);
	CHECK(CFPropertyListCreateWithData(NULL, data, 0, NULL, &error) == NULL && error != NULL);
	if (error != NULL) CFRelease(error);
	CFRelease(data);

	url("../c?d=e#f", "https://example.com/a/b/x", "https://example.com/a/c?d=e#f");
	url("//other.example/", "https://example.com/a", "https://other.example/");
	CFURLRef file = CFURLCreateWithFileSystemPath(NULL, CFSTR("/Library/글꼴 a"), kCFURLPOSIXPathStyle, true);
	// A path of macOS has each letter in its parts.
	CHECK(CFEqual(CFURLGetString(file),
	    CFSTR("file:///Library/%E1%84%80%E1%85%B3%E1%86%AF%E1%84%81%E1%85%A9%E1%86%AF%20a/")));
	CFStringRef last = CFURLCopyLastPathComponent(file);
	CHECK(CFStringCompare(last, CFSTR("글꼴 a"), kCFCompareNonliteral) == kCFCompareEqualTo);
	CFRelease(last);
	CFRelease(file);
	return bench_wrong;
}
