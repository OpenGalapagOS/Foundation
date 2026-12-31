// SPDX-License-Identifier: Apache-2.0
// What matches of a regular expression are replaced by.
#include "classes.h"
#include <CoreFoundation/CFRegularExpression.h>

// A template with the text of the groups for each `$1`. A backslash takes the next character as it is.
CF_EXPORT CFStringRef _CFMatchCreateReplacement(CFStringRef string, const CFRange *groups, CFIndex count,
                                                CFStringRef template) {
    CFMutableStringRef made = CFStringCreateMutable(NULL, 0);
    CFIndex length = CFStringGetLength(template);
    for (CFIndex at = 0; at < length; at++) {
        UniChar one = CFStringGetCharacterAtIndex(template, at);
        UniChar next = at + 1 < length ? CFStringGetCharacterAtIndex(template, at + 1) : 0;
        if (one == '\\' && at + 1 < length) {
            CFStringAppendCharacters(made, &next, 1);
            at++;
        } else if (one == '$' && next >= '0' && next <= '9') {
            // As many digits as still name a group.
            CFIndex group = next - '0';
            for (at++; at + 1 < length; at++) {
                next = CFStringGetCharacterAtIndex(template, at + 1);
                if (next < '0' || next > '9' || 10 * group + next - '0' >= count) break;
                group = 10 * group + next - '0';
            }
            if (group >= count || groups[group].location == kCFNotFound) continue;
            CFStringRef text = CFStringCreateWithSubstring(NULL, string, groups[group]);
            CFStringAppend(made, text);
            CFRelease(text);
        } else {
            CFStringAppendCharacters(made, &one, 1);
        }
    }
    return made;
}

struct replacing {
    CFStringRef string, template;
    CFMutableArrayRef places, texts;
};
static void found(void *context, CFRange *groups, CFIndex count, _CFRegularExpressionMatchingFlags flags,
                  Boolean *stop) {
    struct replacing *its = context;
    if (!groups || !count) return;
    CFDataRef place = CFDataCreate(NULL, (const UInt8 *)groups, sizeof(CFRange));
    CFStringRef text = _CFMatchCreateReplacement(its->string, groups, count, its->template);
    CFArrayAppendValue(its->places, place);
    CFArrayAppendValue(its->texts, text);
    CFRelease(place);
    CFRelease(text);
}
// Replaces what matches in a string that can change, and gives the number of matches.
CF_PRIVATE CFIndex _CFReplaceMatches(NSMutableString *string, CFStringRef pattern, CFOptionFlags options, CFRange range,
                                     CFStringRef template) {
    BOOL sensitive = !(options & kCFCompareCaseInsensitive);
    _CFRegularExpressionRef expression =
        _CFRegularExpressionCreate(NULL, pattern, sensitive ? 0 : _kCFRegularExpressionCaseInsensitive, NULL);
    if (!expression) return 0;
    struct replacing its = {CFStringCreateCopy(NULL, (CFStringRef)string), template,
                            CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks),
                            CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks)};
    _CFRegularExpressionEnumerateMatchesInString(
        expression, its.string, options & kCFCompareAnchored ? _kCFRegularExpressionMatchingAnchored : 0, range, &its,
        found);
    CFIndex count = CFArrayGetCount(its.places);
    for (CFIndex one = count; one-- > 0;) {
        CFRange place = *(const CFRange *)CFDataGetBytePtr(CFArrayGetValueAtIndex(its.places, one));
        [string replaceCharactersInRange:NSMakeRange((NSUInteger)place.location, (NSUInteger)place.length)
                              withString:(NSString *)CFArrayGetValueAtIndex(its.texts, one)];
    }
    CFRelease(its.string);
    CFRelease(its.places);
    CFRelease(its.texts);
    CFRelease(expression);
    return count;
}
