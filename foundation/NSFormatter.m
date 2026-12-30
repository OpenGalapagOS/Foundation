// SPDX-License-Identifier: Apache-2.0
// What makes text of a value, and a value of text.
#import "common.h"

@implementation NSFormatter
- (id)copyWithZone:(NSZone *)zone {
    return [[[self class] alloc] init];
}
- (NSString *)stringForObjectValue:(id)object {
    ABSTRACT;
}
- (NSAttributedString *)attributedStringForObjectValue:(id)object withDefaultAttributes:(NSDictionary *)attributes {
    return nil;
}
- (NSString *)editingStringForObjectValue:(id)object {
    return [self stringForObjectValue:object];
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string errorDescription:(NSString **)error {
    ABSTRACT;
}
- (BOOL)isPartialStringValid:(NSString *)string
            newEditingString:(NSString **)other
            errorDescription:(NSString **)error {
    if (other) *other = nil;
    if (error) *error = nil;
    return YES;
}
- (BOOL)isPartialStringValid:(NSString **)string
       proposedSelectedRange:(NSRange *)selected
              originalString:(NSString *)original
       originalSelectedRange:(NSRange)before
            errorDescription:(NSString **)error {
    NSString *other = nil;
    if ([self isPartialStringValid:*string newEditingString:&other errorDescription:error]) return YES;
    if (!other) return NO;
    *string = other;
    if (selected) *selected = NSMakeRange([other length], 0);
    return NO;
}
@end
