// SPDX-License-Identifier: Apache-2.0
// What conditions and the expressions in them have between them.
#import "coder.h"

#define HIDDEN __attribute__((visibility("hidden")))
// Where the arguments of a format come from: an array, or a call.
struct arguments {
    NSArray *array;
    va_list *list;
};
HIDDEN NSPredicate *_NSParsePredicate(NSString *format, struct arguments arguments);
HIDDEN NSExpression *_NSParseExpression(NSString *format, struct arguments arguments);
// The words of a format that mean something, in capital letters.
HIDDEN BOOL _NSIsPredicateWord(NSString *word);

@interface NSExpression (NSPredicateParts)
// As it stands in a format. In parentheses when it is made of parts and stands among others.
- (NSString *)_formatInside:(BOOL)inside;
- (NSExpression *)_replacing:(NSDictionary *)variables;
- (void)_hold;
@end
@interface NSPredicate (NSPredicateParts)
- (void)_hold;
@end
