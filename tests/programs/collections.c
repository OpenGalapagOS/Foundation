// SPDX-License-Identifier: Apache-2.0
// Arrays, dictionaries, sets, numbers and data.
#include <CoreFoundation/CoreFoundation.h>
#include <bench.h>
#include <math.h>
#include <string.h>

static CFComparisonResult by_number(const void *one, const void *other, void *none)
{
	return CFNumberCompare(one, other, NULL);
}

static void add(const void *value, void *sum)
{
	int number;

	CFNumberGetValue(value, kCFNumberIntType, &number);
	*(int *)sum += number;
}

int bench_main(void)
{
	CFMutableArrayRef array = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
	for (int i = 0; i < 300; i++) {
		int value = i * 7919 % 300;
		CFNumberRef number = CFNumberCreate(NULL, kCFNumberIntType, &value);
		CFArrayAppendValue(array, number);
		CFRelease(number);
	}
	int sum = 0, number = 0;
	CFArrayApplyFunction(array, CFRangeMake(0, 300), add, &sum);
	SAME(sum, 299 * 300 / 2);
	CFArraySortValues(array, CFRangeMake(0, 300), by_number, NULL);
	CFNumberGetValue(CFArrayGetValueAtIndex(array, 299), kCFNumberIntType, &number);
	SAME(number, 299);
	number = 150;
	CFNumberRef wanted = CFNumberCreate(NULL, kCFNumberIntType, &number);
	SAME(CFArrayBSearchValues(array, CFRangeMake(0, 300), wanted, by_number, NULL), 150);
	CFArrayRemoveValueAtIndex(array, 0);
	SAME(CFArrayGetFirstIndexOfValue(array, CFRangeMake(0, 299), wanted), 149);
	CFArrayRef copy = CFArrayCreateCopy(NULL, array);
	CHECK(CFEqual(array, copy));
	CFRelease(copy);
	CFRelease(array);

	CFMutableDictionaryRef dictionary =
	    CFDictionaryCreateMutable(NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
	for (int i = 0; i < 1000; i++) {
		CFStringRef key = CFStringCreateWithFormat(NULL, NULL, CFSTR("key %d"), i);
		CFDictionarySetValue(dictionary, key, wanted);
		CFRelease(key);
	}
	SAME(CFDictionaryGetCount(dictionary), 1000);
	CHECK(CFDictionaryGetValue(dictionary, CFSTR("key 999")) == wanted);
	CHECK(CFDictionaryGetValue(dictionary, CFSTR("key 1000")) == NULL);
	SAME(CFGetRetainCount(wanted), 1001);
	CFDictionaryRemoveAllValues(dictionary);
	SAME(CFGetRetainCount(wanted), 1);
	CFRelease(dictionary);
	CFRelease(wanted);

	const void *values[] = {CFSTR("a"), CFSTR("b"), CFSTR("a")};
	CFSetRef set = CFSetCreate(NULL, values, 3, &kCFTypeSetCallBacks);
	CHECK(CFSetGetCount(set) == 2 && CFSetContainsValue(set, CFSTR("b")) && !CFSetContainsValue(set, CFSTR("c")));
	CFRelease(set);

	double real = 2.5;
	long long whole = 1LL << 40;
	CFNumberRef one = CFNumberCreate(NULL, kCFNumberDoubleType, &real);
	CFNumberRef other = CFNumberCreate(NULL, kCFNumberLongLongType, &whole);
	CHECK(CFNumberIsFloatType(one) && !CFNumberIsFloatType(other));
	CHECK(CFNumberCompare(one, other, NULL) == kCFCompareLessThan);
	CHECK(!CFNumberGetValue(other, kCFNumberIntType, &number));
	CHECK(CFNumberGetValue(other, kCFNumberDoubleType, &real) && real == 0x1p40);
	CFRelease(one);
	CFRelease(other);
	CHECK(CFBooleanGetValue(kCFBooleanTrue) && !CFBooleanGetValue(kCFBooleanFalse));
	CHECK(CFGetTypeID(kCFBooleanTrue) == CFBooleanGetTypeID() && CFGetTypeID(kCFNull) == CFNullGetTypeID());

	CFMutableDataRef data = CFDataCreateMutable(NULL, 0);
	CFDataAppendBytes(data, (const UInt8 *)"hello world", 11);
	CFDataReplaceBytes(data, CFRangeMake(0, 5), (const UInt8 *)"bye", 3);
	CHECK(CFDataGetLength(data) == 9 && !memcmp(CFDataGetBytePtr(data), "bye world", 9));
	CFRelease(data);

	CFUUIDRef uuid = CFUUIDCreateFromString(NULL, CFSTR("01020304-0506-0708-090A-0B0C0D0E0F10"));
	CHECK(CFUUIDGetUUIDBytes(uuid).byte15 == 16);
	CFRelease(uuid);
	CHECK(kCFCoreFoundationVersionNumber > kCFCoreFoundationVersionNumber10_11_Max);
	return bench_wrong;
}
