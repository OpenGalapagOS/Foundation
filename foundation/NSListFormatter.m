// SPDX-License-Identifier: Apache-2.0
// Several things as one text, with the commas and the word a language puts between them.
#import "coder.h"
#include <CoreFoundation/CFListFormatter.h>

@implementation NSListFormatter
- (id)copyWithZone:(NSZone *)zone {
    NSListFormatter *copy = [super copyWithZone:zone];
    [copy setLocale:_locale];
    [copy setItemFormatter:_itemFormatter];
    return copy;
}
- (void)dealloc {
    [_locale release];
    [_itemFormatter release];
    [super dealloc];
}
- (NSLocale *)locale {
    return _locale ? _locale : [NSLocale currentLocale];
}
- (void)setLocale:(NSLocale *)value {
    [_locale autorelease];
    _locale = [value copy];
}
- (NSFormatter *)itemFormatter {
    return _itemFormatter;
}
- (void)setItemFormatter:(NSFormatter *)value {
    [_itemFormatter autorelease];
    _itemFormatter = [value copy];
}

+ (NSString *)localizedStringByJoiningStrings:(NSArray *)strings {
    return [[[[self alloc] init] autorelease] stringFromItems:strings];
}
- (NSString *)stringFromItems:(NSArray *)items {
    CHECK(items, "there are no items");
    NSMutableArray *strings = [NSMutableArray array];
    for (id item in items) {
        NSString *string = [_itemFormatter stringForObjectValue:item];
        if (!string && [item isKindOfClass:[NSString class]]) string = item;
        if (!string && [item respondsToSelector:@selector(descriptionWithLocale:)])
            string = [item descriptionWithLocale:[self locale]];
        [strings addObject:string ? string : [item description]];
    }
    if (![strings count]) return @"";
    CFListFormatterRef formatter = _CFListFormatterCreate(kCFAllocatorSystemDefault, (CFLocaleRef)[self locale]);
    CFStringRef string =
        _CFListFormatterCreateStringByJoiningStrings(kCFAllocatorSystemDefault, formatter, (CFArrayRef)strings);
    CFRelease(formatter);
    return [(id)string autorelease];
}
- (NSString *)stringForObjectValue:(id)object {
    return [object isKindOfClass:[NSArray class]] ? [self stringFromItems:object] : nil;
}

- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeObject:_locale forKey:@"NS.locale"];
    [coder encodeObject:_itemFormatter forKey:@"NS.itemFormatter"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    _locale = [[coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"] copy];
    _itemFormatter = [[coder decodeObjectOfClass:[NSFormatter class] forKey:@"NS.itemFormatter"] copy];
    return self;
}
@end
