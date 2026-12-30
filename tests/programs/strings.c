// SPDX-License-Identifier: Apache-2.0
// CFString: constant strings, text in and out, finding, changing, formats and the rules of Unicode.
#include <CoreFoundation/CoreFoundation.h>
#include <bench.h>
#include <string.h>

// Takes the value.
static void is(CFStringRef value, const char *wanted, int line)
{
	char text[256] = "nothing";

	if (value == NULL || !CFStringGetCString(value, text, sizeof(text), kCFStringEncodingUTF8) || strcmp(text, wanted)) {
		printf("line %d: %s is not %s\n", line, text, wanted);
		bench_wrong++;
	}
	if (value != NULL) CFRelease(value);
}
#define IS(value, wanted) is(value, wanted, __LINE__)

int bench_main(void)
{
	CFStringRef constant = CFSTR("Galapagos");
	SAME(CFStringGetLength(constant), 9);
	CHECK(CFGetTypeID(constant) == CFStringGetTypeID());
	CHECK(CFStringGetCharacterAtIndex(constant, 4) == 'p');
	CHECK(CFRetain(constant) == constant);
	CFRelease(constant);
	SAME(CFStringGetLength(CFSTR("갈라파고스")), 5);

	CFStringRef korean = CFStringCreateWithCString(NULL, "갈라파고스 OS", kCFStringEncodingUTF8);
	SAME(CFStringGetLength(korean), 8);
	CHECK(CFStringGetCharacterAtIndex(korean, 0) == 0xAC08);
	CHECK(CFEqual(korean, CFSTR("갈라파고스 OS")) && CFHash(korean) == CFHash(CFSTR("갈라파고스 OS")));
	IS(CFStringCreateWithSubstring(NULL, korean, CFRangeMake(6, 2)), "OS");
	CFDataRef data = CFStringCreateExternalRepresentation(NULL, korean, kCFStringEncodingDOSKorean, 0);
	CHECK(data != NULL && CFDataGetLength(data) == 13 && CFDataGetBytePtr(data)[0] == 0xB0);
	IS(CFStringCreateFromExternalRepresentation(NULL, data, kCFStringEncodingDOSKorean), "갈라파고스 OS");
	CFRelease(data);
	CFRelease(korean);

	CFRange found = CFStringFind(CFSTR("one Two three"), CFSTR("two"), kCFCompareCaseInsensitive);
	CHECK(found.location == 4 && found.length == 3);
	CHECK(CFStringFind(constant, CFSTR("z"), 0).location == kCFNotFound);
	CHECK(CFStringHasPrefix(constant, CFSTR("Gala")) && CFStringHasSuffix(constant, CFSTR("gos")));
	CHECK(CFStringCompare(CFSTR("file9"), CFSTR("file10"), kCFCompareNumerically) == kCFCompareLessThan);
	CHECK(CFStringCompare(CFSTR("a"), CFSTR("b"), 0) == kCFCompareLessThan);
	// The two ways to write one letter are equal, but not when they are asked to be the same.
	CHECK(CFStringCompare(CFSTR("\u00e9"), CFSTR("e\u0301"), kCFCompareNonliteral) == kCFCompareEqualTo);
	CHECK(CFStringCompare(CFSTR("\u00e9"), CFSTR("e\u0301"), 0) != kCFCompareEqualTo);

	CFMutableStringRef text = CFStringCreateMutable(NULL, 0);
	CFStringAppend(text, CFSTR("  abc"));
	CFStringAppendCString(text, "-def ", kCFStringEncodingASCII);
	CFStringTrimWhitespace(text);
	SAME(CFStringFindAndReplace(text, CFSTR("-"), CFSTR(" + "), CFRangeMake(0, CFStringGetLength(text)), 0), 1);
	CFStringUppercase(text, NULL);
	CFStringInsert(text, 0, CFSTR("각"));
	CFStringNormalize(text, kCFStringNormalizationFormD);
	SAME(CFStringGetLength(text), 12);
	CFStringNormalize(text, kCFStringNormalizationFormC);
	IS(text, "각ABC + DEF");
	text = CFStringCreateMutableCopy(NULL, 0, CFSTR("straße İ"));
	CFStringUppercase(text, NULL);
	IS(text, "STRASSE İ");
	text = CFStringCreateMutableCopy(NULL, 0, CFSTR("갈라파고스"));
	CHECK(CFStringTransform(text, NULL, kCFStringTransformToLatin, false));
	IS(text, "gallapagoseu");

	IS(CFStringCreateWithFormat(NULL, NULL, CFSTR("%d|%5.2f|%@|%s|%lx|%c|%%"), -42, 3.14159, CFSTR("텍스트"), "C",
	       255L, 'z'),
	    "-42| 3.14|텍스트|C|ff|z|%");
	IS(CFStringCreateWithFormat(NULL, NULL, CFSTR("%2$@ %1$@"), CFSTR("one"), CFSTR("two")), "two one");
	CHECK(CFStringGetIntValue(CFSTR(" 123x")) == 123 && CFStringGetDoubleValue(CFSTR("-2.5e3")) == -2500);

	CFArrayRef parts = CFStringCreateArrayBySeparatingStrings(NULL, CFSTR("a,b,,c"), CFSTR(","));
	SAME(CFArrayGetCount(parts), 4);
	IS(CFStringCreateByCombiningStrings(NULL, parts, CFSTR("+")), "a+b++c");
	CFRelease(parts);
	// A family is one letter for whoever reads it.
	CFRange letter = CFStringGetRangeOfComposedCharactersAtIndex(CFSTR("x👨‍👩‍👧y"), 3);
	CHECK(letter.location == 1 && letter.length == 8);
	CHECK(CFCharacterSetIsCharacterMember(CFCharacterSetGetPredefined(kCFCharacterSetLetter), 0xAC08));
	return bench_wrong;
}
