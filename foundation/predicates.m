// SPDX-License-Identifier: Apache-2.0
// The language of conditions. The text is cut into words first, with the arguments in their places, so that the
// reader can go back where a parenthesis turns out to be of the other kind.
#import "predicates.h"

enum kind { END, SIGN, WORD, FUNCTION, VARIABLE, VALUE, PATH };
struct token {
    enum kind kind;
    NSString *text; // A sign as it is, a word with its letters as they were.
    id value;
    NSUInteger at;
};
struct reader {
    NSString *format;
    struct token *tokens;
    NSUInteger count, at, furthest;
};

BOOL _NSIsPredicateWord(NSString *word) {
    static NSSet *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *all = @"AND OR NOT ANY SOME ALL NONE BETWEEN CONTAINS BEGINSWITH ENDSWITH LIKE MATCHES IN SELF TRUE "
                        @"YES FALSE NO NULL NIL TRUEPREDICATE FALSEPREDICATE FIRST LAST SIZE CAST SUBQUERY FUNCTION "
                        @"TERNARY UNION INTERSECT MINUS ANYKEY";
        words = [[NSSet alloc] initWithArray:[all componentsSeparatedByString:@" "]];
    });
    return [words containsObject:word];
}

#pragma mark Words

static void wrong(struct reader *reader, NSUInteger at) __attribute__((noreturn));
static void wrong(struct reader *reader, NSUInteger at) {
    NSString *format = reader->format;
    [NSException raise:NSInvalidArgumentException
                format:@"Unable to parse the format string \"%@\": it can not be read from \"%@\" on", format,
                       [format substringFromIndex:MIN(at, [format length])]];
    abort();
}
static struct token *add(struct reader *reader, enum kind kind, NSString *text, id value, NSUInteger at) {
    if (reader->count % 32 == 0) reader->tokens = reallocf(reader->tokens, (reader->count + 32) * sizeof(struct token));
    reader->tokens[reader->count] = (struct token){kind, text, value, at};
    return &reader->tokens[reader->count++];
}
static BOOL starts_name(unichar character) {
    return character == '_' || character == '@' || character == '#' || character >= 0x80 ||
           (character >= 'a' && character <= 'z') || (character >= 'A' && character <= 'Z');
}
static BOOL is_digit(unichar character) { return character >= '0' && character <= '9'; }
static BOOL in_name(unichar character) { return starts_name(character) || is_digit(character) || character == '$'; }

// The argument that a place in the format stands for.
static NSUInteger argument(struct reader *reader, struct arguments *arguments, NSUInteger *next, NSUInteger at) {
    NSString *format = reader->format;
    NSUInteger length = [format length], start = at++;
#define CHARACTER (at < length ? [format characterAtIndex:at] : 0)
    int longs = 0;
    for (;; at++) {
        unichar one = CHARACTER;
        if (one == 'l' || one == 'q' || one == 'z' || one == 't' || one == 'j')
            longs++;
        else if (one != 'h' && one != '.' && !is_digit(one))
            break;
    }
    unichar kind = CHARACTER;
    id value = nil;
    if (!kind || !strchr("@KdDiuUxXocCfFeEgGaAsSp", kind)) wrong(reader, start);
    if (arguments->array) {
        if (*next >= [arguments->array count])
            [NSException raise:NSInvalidArgumentException format:@"Not enough arguments for the format \"%@\"", format];
        value = [arguments->array objectAtIndex:(*next)++];
        if (value == [NSNull null]) value = nil;
    } else {
        va_list *list = arguments->list;
        switch (kind) {
        case '@':
        case 'K': value = va_arg(*list, id); break;
        case 'c':
        case 'C': value = @(va_arg(*list, int)); break;
        case 'd':
        case 'D':
        case 'i': value = longs ? @(va_arg(*list, long long)) : @(va_arg(*list, int)); break;
        case 'u':
        case 'U':
        case 'x':
        case 'X':
        case 'o': value = longs ? @(va_arg(*list, unsigned long long)) : @(va_arg(*list, unsigned)); break;
        case 's': {
            const char *text = va_arg(*list, const char *);
            value = text ? [NSString stringWithUTF8String:text] : nil;
            break;
        }
        case 'S': {
            const unichar *text = va_arg(*list, const unichar *);
            NSUInteger count = 0;
            while (text && text[count]) count++;
            value = text ? [NSString stringWithCharacters:text length:count] : nil;
            break;
        }
        case 'p': value = [NSValue valueWithPointer:va_arg(*list, void *)]; break;
        default: value = @(va_arg(*list, double)); break;
        }
    }
    if (kind == 'K') {
        if (![value isKindOfClass:[NSString class]]) wrong(reader, start);
        add(reader, PATH, value, nil, start);
    } else {
        add(reader, VALUE, nil, value, start);
    }
    return at + 1;
}
static NSUInteger text(struct reader *reader, NSUInteger at) {
    NSString *format = reader->format;
    NSUInteger length = [format length], start = at;
    unichar quote = [format characterAtIndex:at++];
    NSMutableString *made = [NSMutableString string];
    for (;; at++) {
        unichar one = CHARACTER;
        if (at >= length) wrong(reader, start);
        if (one == quote) break;
        if (one == '\\') {
            at++;
            one = CHARACTER;
            int digits = one == 'x' ? 2 : one == 'u' ? 4 : 0;
            static const char from[] = "ntrabfv0", to[] = "\n\t\r\a\b\f\v";
            const char *known = one && one < 0x80 ? strchr(from, one) : NULL;
            if (digits && at + digits < length) {
                unsigned value = 0;
                NSScanner *scanner =
                    [NSScanner scannerWithString:[format substringWithRange:NSMakeRange(at + 1, digits)]];
                if (![scanner scanHexInt:&value]) wrong(reader, start);
                one = (unichar)value;
                at += digits;
            } else if (known) {
                one = to[known - from];
            }
        }
        [made appendFormat:@"%C", one];
    }
    add(reader, VALUE, nil, made, start);
    return at + 1;
}
static NSUInteger figures(struct reader *reader, NSUInteger at) {
    NSString *format = reader->format;
    NSUInteger length = [format length], start = at;
    unichar first = CHARACTER, second = at + 1 < length ? [format characterAtIndex:at + 1] | 0x20 : 0;
    int bits = first == '0' && second == 'x'   ? 4
               : first == '0' && second == 'o' ? 3
               : first == '0' && second == 'b' ? 1
                                               : 0;
    if (bits) {
        unsigned long long value = 0;
        for (at += 2; in_name(CHARACTER); at++) {
            unichar one = CHARACTER | 0x20;
            int digit = is_digit(CHARACTER) ? CHARACTER - '0' : one >= 'a' && one <= 'f' ? one - 'a' + 10 : 99;
            if (digit >= 1 << bits) wrong(reader, start);
            value = value << bits | (unsigned)digit;
        }
        add(reader, VALUE, nil, @((long long)value), start);
        return at;
    }
    BOOL is_whole = YES;
    while (is_digit(CHARACTER)) at++;
    if (CHARACTER == '.' && at + 1 < length && is_digit([format characterAtIndex:at + 1])) {
        is_whole = NO;
        for (at++; is_digit(CHARACTER);) at++;
    }
    if ((CHARACTER | 0x20) == 'e') {
        NSUInteger exponent = at + 1;
        unichar sign = exponent < length ? [format characterAtIndex:exponent] : 0;
        if (sign == '-' || sign == '+') exponent++;
        if (exponent < length && is_digit([format characterAtIndex:exponent])) {
            is_whole = NO;
            for (at = exponent; is_digit(CHARACTER);) at++;
        }
    }
    NSString *digits = [format substringWithRange:NSMakeRange(start, at - start)];
    if (is_whole && at - start > 18) {
        long long value = 0;
        [[NSScanner scannerWithString:digits] scanLongLong:&value];
        is_whole = value != LLONG_MAX;
    }
    add(reader, VALUE, nil, is_whole ? @([digits longLongValue]) : @([digits doubleValue]), start);
    return at;
}
static void cut(struct reader *reader, struct arguments arguments) {
    NSString *format = reader->format;
    NSUInteger length = [format length], at = 0, next = 0;
    NSCharacterSet *blanks = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    while (at < length) {
        unichar one = CHARACTER;
        NSUInteger start = at;
        if ([blanks characterIsMember:one]) {
            at++;
        } else if (one == '%') {
            at = argument(reader, &arguments, &next, at);
        } else if (one == '"' || one == '\'') {
            at = text(reader, at);
        } else if (is_digit(one) || (one == '.' && at + 1 < length && is_digit([format characterAtIndex:at + 1]) &&
                                     !(reader->count && reader->tokens[reader->count - 1].kind != SIGN))) {
            at = figures(reader, at);
        } else if (one == '$') {
            for (at++; in_name(CHARACTER);) at++;
            add(reader, VARIABLE, [format substringWithRange:NSMakeRange(start + 1, at - start - 1)], nil, start);
        } else if (starts_name(one)) {
            for (at++; in_name(CHARACTER);) at++;
            // The name of a function may have colons in it.
            NSUInteger end = at;
            while (end < length && ([format characterAtIndex:end] == ':' || in_name([format characterAtIndex:end])))
                end++;
            BOOL is_function = end > at && end < length && [format characterAtIndex:end] == '(' &&
                               [format characterAtIndex:end - 1] == ':';
            if (is_function) at = end;
            NSString *name = [format substringWithRange:NSMakeRange(start, at - start)];
            // Whatever comes after the sign is no word of the language.
            if (one == '#' && [name length] > 1)
                add(reader, PATH, [name substringFromIndex:1], nil, start);
            else
                add(reader, is_function ? FUNCTION : WORD, name, nil, start);
        } else {
            static const char signs[][4] = {
                "**", "==", "=<", "<=", "=>", ">=", "!=", "<>", "&&", "||", "<<", ">>", ":="};
            NSString *sign = [format substringWithRange:NSMakeRange(at, 1)];
            if (at + 1 < length)
                for (size_t which = 0; which < sizeof(signs) / sizeof(*signs); which++)
                    if (one == (unichar)signs[which][0] && [format characterAtIndex:at + 1] == (unichar)signs[which][1])
                        sign = [NSString stringWithUTF8String:signs[which]];
            add(reader, SIGN, sign, nil, at);
            at += [sign length];
        }
    }
    add(reader, END, @"", nil, length);
    reader->count--;
}
#undef CHARACTER

#pragma mark Reading. What can not be read is nothing, and the place goes back.

#define NOW (&reader->tokens[reader->at])
static void pass(struct reader *reader) {
    if (reader->at < reader->count) reader->at++;
    if (reader->at > reader->furthest) reader->furthest = reader->at;
}
static BOOL is_word(struct reader *reader, NSString *word) {
    return NOW->kind == WORD && [NOW->text caseInsensitiveCompare:word] == NSOrderedSame;
}
static BOOL take_word(struct reader *reader, NSString *word) {
    if (!is_word(reader, word)) return NO;
    pass(reader);
    return YES;
}
static BOOL take(struct reader *reader, NSString *sign) {
    if (NOW->kind != SIGN || ![NOW->text isEqual:sign]) return NO;
    pass(reader);
    return YES;
}
static NSPredicate *read_or(struct reader *reader);
static NSExpression *read_expression(struct reader *reader);

static NSArray *read_list(struct reader *reader, NSString *end) {
    NSMutableArray *parts = [NSMutableArray array];
    if (take(reader, end)) return parts;
    do {
        NSExpression *one = read_expression(reader);
        if (!one) return nil;
        [parts addObject:one];
    } while (take(reader, @","));
    return take(reader, end) ? parts : nil;
}
// The names that functions have in the language, and those that they have as messages.
static NSExpression *call(NSString *name, NSArray *arguments) {
    if (!arguments) return nil;
    return [NSExpression expressionForFunction:name arguments:arguments];
}
static NSExpression *read_primary(struct reader *reader) {
    struct token *now = NOW;
    NSUInteger start = reader->at;
    pass(reader);
    switch (now->kind) {
    case VALUE: return [NSExpression expressionForConstantValue:now->value];
    case VARIABLE: return [now->text length] ? [NSExpression expressionForVariable:now->text] : nil;
    case PATH: return [NSExpression expressionForKeyPath:now->text];
    case FUNCTION: return take(reader, @"(") ? call(now->text, read_list(reader, @")")) : nil;
    case SIGN:
        if ([now->text isEqual:@"("]) {
            NSExpression *inside = read_expression(reader);
            return inside && take(reader, @")") ? inside : nil;
        }
        if ([now->text isEqual:@"{"]) {
            NSArray *parts = read_list(reader, @"}");
            return parts ? [NSExpression expressionForAggregate:parts] : nil;
        }
        return nil;
    case END: return nil;
    case WORD: break;
    }
    NSString *word = [now->text uppercaseString];
    if ([word isEqual:@"SELF"]) return [NSExpression expressionForEvaluatedObject];
    if ([word isEqual:@"TRUE"] || [word isEqual:@"YES"]) return [NSExpression expressionForConstantValue:@YES];
    if ([word isEqual:@"FALSE"] || [word isEqual:@"NO"]) return [NSExpression expressionForConstantValue:@NO];
    if ([word isEqual:@"NULL"] || [word isEqual:@"NIL"]) return [NSExpression expressionForConstantValue:nil];
    if ([word isEqual:@"ANYKEY"]) return [NSExpression expressionForAnyKey];
    BOOL is_call = NOW->kind == SIGN && [NOW->text isEqual:@"("];
    if (is_call) pass(reader);
    if (is_call && [word isEqual:@"SUBQUERY"]) {
        NSExpression *collection = read_expression(reader);
        if (!collection || !take(reader, @",") || NOW->kind != VARIABLE) return nil;
        NSString *variable = NOW->text;
        pass(reader);
        NSPredicate *predicate = take(reader, @",") ? read_or(reader) : nil;
        if (!predicate || !take(reader, @")")) return nil;
        return [NSExpression expressionForSubquery:collection usingIteratorVariable:variable predicate:predicate];
    }
    if (is_call && [word isEqual:@"TERNARY"]) {
        NSPredicate *predicate = read_or(reader);
        NSArray *parts = predicate && take(reader, @",") ? read_list(reader, @")") : nil;
        if ([parts count] != 2) return nil;
        return [NSExpression expressionForConditional:predicate trueExpression:parts[0] falseExpression:parts[1]];
    }
    if (is_call && [word isEqual:@"CAST"]) return call(@"castObject:toType:", read_list(reader, @")"));
    if (is_call && [word isEqual:@"FUNCTION"]) {
        NSArray *parts = read_list(reader, @")");
        if ([parts count] < 2 || [parts[1] expressionType] != NSConstantValueExpressionType ||
            ![[parts[1] constantValue] isKindOfClass:[NSString class]])
            return nil;
        return [NSExpression expressionForFunction:parts[0]
                                      selectorName:[parts[1] constantValue]
                                         arguments:[parts subarrayWithRange:NSMakeRange(2, [parts count] - 2)]];
    }
    if (is_call) return call(now->text, read_list(reader, @")"));
    if (_NSIsPredicateWord(word)) {
        reader->at = start;
        return nil;
    }
    return [NSExpression expressionForKeyPath:now->text];
}
static NSExpression *read_parts(struct reader *reader) {
    NSExpression *made = read_primary(reader);
    while (made) {
        if (take(reader, @".")) {
            if (NOW->kind != WORD && NOW->kind != PATH) return nil;
            NSString *name = NOW->text;
            pass(reader);
            if ([made expressionType] == NSEvaluatedObjectExpressionType) {
                made = [NSExpression expressionForKeyPath:name];
            } else if ([made expressionType] == NSKeyPathExpressionType) {
                made = [NSExpression expressionForKeyPath:[NSString stringWithFormat:@"%@.%@", [made keyPath], name]];
            } else if ([made expressionType] == NSFunctionExpressionType &&
                       [[made function] isEqual:@"valueForKeyPath:"]) {
                name = [NSString stringWithFormat:@"%@.%@", [made keyPath], name];
                made = [NSExpression expressionForFunction:[made operand]
                                              selectorName:@"valueForKeyPath:"
                                                 arguments:@[ [NSExpression expressionForConstantValue:name] ]];
            } else {
                made = [NSExpression expressionForFunction:made
                                              selectorName:@"valueForKeyPath:"
                                                 arguments:@[ [NSExpression expressionForConstantValue:name] ]];
            }
        } else if (take(reader, @"[")) {
            NSExpression *index = nil;
            for (NSString *one in @[ @"FIRST", @"LAST", @"SIZE" ])
                if (!index && take_word(reader, one)) index = [NSExpression expressionForConstantValue:one];
            if (!index) index = read_expression(reader);
            if (!index || !take(reader, @"]")) return nil;
            made = [NSExpression expressionForFunction:@"objectFrom:withIndex:" arguments:@[ made, index ]];
        } else {
            return made;
        }
    }
    return nil;
}
static NSExpression *read_signed(struct reader *reader) {
    if (take(reader, @"-")) {
        NSExpression *made = read_signed(reader);
        if ([made expressionType] == NSConstantValueExpressionType &&
            [[made constantValue] isKindOfClass:[NSNumber class]]) {
            NSNumber *value = [made constantValue];
            BOOL is_whole = strchr("fd", *[value objCType]) == NULL;
            return [NSExpression
                expressionForConstantValue:is_whole ? @(-[value longLongValue]) : @(-[value doubleValue])];
        }
        return made ? call(@"from:subtract:", @[ [NSExpression expressionForConstantValue:@0], made ]) : nil;
    }
    if (take(reader, @"~")) {
        NSExpression *made = read_signed(reader);
        return made ? call(@"onesComplement:", @[ made ]) : nil;
    }
    return read_parts(reader);
}

// The signs between two expressions, those that bind the least first.
static const struct {
    int level;
    __unsafe_unretained NSString *sign, *function;
} between[] = {
    {0, @"|", @"bitwiseOr:with:"}, {0, @"^", @"bitwiseXor:with:"}, {0, @"&", @"bitwiseAnd:with:"},
    {1, @"<<", @"leftshift:by:"},  {1, @">>", @"rightshift:by:"},  {2, @"+", @"add:to:"},
    {2, @"-", @"from:subtract:"},  {3, @"*", @"multiply:by:"},     {3, @"/", @"divide:by:"},
    {4, @"**", @"raise:toPower:"},
};
static NSExpression *read_level(struct reader *reader, int level) {
    if (level > 4) return read_signed(reader);
    NSExpression *left = read_level(reader, level + 1);
    while (left) {
        NSString *function = nil;
        for (size_t one = 0; one < sizeof(between) / sizeof(*between) && !function; one++)
            if (between[one].level == level && take(reader, between[one].sign)) function = between[one].function;
        if (!function) return left;
        // A power of a power is read from the right.
        NSExpression *right = read_level(reader, level == 4 ? 4 : level + 1);
        left = right ? call(function, @[ left, right ]) : nil;
    }
    return nil;
}
static NSExpression *read_expression(struct reader *reader) {
    NSExpression *left = read_level(reader, 0);
    while (left) {
        int which = take_word(reader, @"UNION")       ? 1
                    : take_word(reader, @"INTERSECT") ? 2
                    : take_word(reader, @"MINUS")     ? 3
                                                      : 0;
        if (!which) return left;
        NSExpression *right = read_level(reader, 0);
        if (!right) return nil;
        left = which == 1   ? [NSExpression expressionForUnionSet:left with:right]
               : which == 2 ? [NSExpression expressionForIntersectSet:left with:right]
                            : [NSExpression expressionForMinusSet:left with:right];
    }
    return nil;
}

static BOOL read_operator(struct reader *reader, NSPredicateOperatorType *type) {
    static const struct {
        __unsafe_unretained NSString *text;
        NSPredicateOperatorType type;
    } known[] = {
        {@"=", NSEqualToPredicateOperatorType},
        {@"==", NSEqualToPredicateOperatorType},
        {@"!=", NSNotEqualToPredicateOperatorType},
        {@"<>", NSNotEqualToPredicateOperatorType},
        {@"<", NSLessThanPredicateOperatorType},
        {@"<=", NSLessThanOrEqualToPredicateOperatorType},
        {@"=<", NSLessThanOrEqualToPredicateOperatorType},
        {@">", NSGreaterThanPredicateOperatorType},
        {@">=", NSGreaterThanOrEqualToPredicateOperatorType},
        {@"=>", NSGreaterThanOrEqualToPredicateOperatorType},
        {@"MATCHES", NSMatchesPredicateOperatorType},
        {@"LIKE", NSLikePredicateOperatorType},
        {@"BEGINSWITH", NSBeginsWithPredicateOperatorType},
        {@"ENDSWITH", NSEndsWithPredicateOperatorType},
        {@"IN", NSInPredicateOperatorType},
        {@"CONTAINS", NSContainsPredicateOperatorType},
        {@"BETWEEN", NSBetweenPredicateOperatorType},
    };
    for (size_t one = 0; one < sizeof(known) / sizeof(*known); one++)
        if (one < 10 ? take(reader, known[one].text) : take_word(reader, known[one].text)) {
            *type = known[one].type;
            return YES;
        }
    return NO;
}
static NSPredicate *read_comparison(struct reader *reader) {
    NSComparisonPredicateModifier modifier = NSDirectPredicateModifier;
    BOOL none = NO;
    if (take_word(reader, @"ANY") || take_word(reader, @"SOME") || (none = take_word(reader, @"NONE")))
        modifier = NSAnyPredicateModifier;
    else if (take_word(reader, @"ALL"))
        modifier = NSAllPredicateModifier;
    NSExpression *left = read_expression(reader);
    NSPredicateOperatorType type;
    if (!left || !read_operator(reader, &type)) return nil;
    NSComparisonPredicateOptions options = 0;
    if (take(reader, @"[")) {
        NSString *letters = NOW->kind == WORD ? [NOW->text lowercaseString] : @"";
        for (NSUInteger one = 0; one < [letters length]; one++) switch ([letters characterAtIndex:one]) {
            case 'c': options |= NSCaseInsensitivePredicateOption; break;
            case 'd': options |= NSDiacriticInsensitivePredicateOption; break;
            case 'n': options |= NSNormalizedPredicateOption; break;
            case 'l': break;
            default: return nil;
            }
        pass(reader);
        if (!take(reader, @"]")) return nil;
    }
    NSExpression *right = read_expression(reader);
    if (!right) return nil;
    NSPredicate *made = [NSComparisonPredicate predicateWithLeftExpression:left
                                                           rightExpression:right
                                                                  modifier:modifier
                                                                      type:type
                                                                   options:options];
    return none ? [NSCompoundPredicate notPredicateWithSubpredicate:made] : made;
}
static NSPredicate *read_not(struct reader *reader) {
    if (take_word(reader, @"NOT") || take(reader, @"!")) {
        NSPredicate *part = read_not(reader);
        return part ? [NSCompoundPredicate notPredicateWithSubpredicate:part] : nil;
    }
    if (take_word(reader, @"TRUEPREDICATE")) return [NSPredicate predicateWithValue:YES];
    if (take_word(reader, @"FALSEPREDICATE")) return [NSPredicate predicateWithValue:NO];
    NSUInteger start = reader->at;
    NSPredicate *made = read_comparison(reader);
    if (made) return made;
    // A parenthesis around a condition, and not around a part of a value.
    reader->at = start;
    if (!take(reader, @"(")) return nil;
    made = read_or(reader);
    return made && take(reader, @")") ? made : nil;
}
static NSPredicate *read_and(struct reader *reader) {
    NSMutableArray *parts = [NSMutableArray array];
    do {
        NSPredicate *one = read_not(reader);
        if (!one) return nil;
        [parts addObject:one];
    } while (take_word(reader, @"AND") || take(reader, @"&&"));
    return [parts count] == 1 ? parts[0] : [NSCompoundPredicate andPredicateWithSubpredicates:parts];
}
static NSPredicate *read_or(struct reader *reader) {
    NSMutableArray *parts = [NSMutableArray array];
    do {
        NSPredicate *one = read_and(reader);
        if (!one) return nil;
        [parts addObject:one];
    } while (take_word(reader, @"OR") || take(reader, @"||"));
    return [parts count] == 1 ? parts[0] : [NSCompoundPredicate orPredicateWithSubpredicates:parts];
}

static id parse(NSString *format, struct arguments arguments, id (*read)(struct reader *)) {
    if (!format) [NSException raise:NSInvalidArgumentException format:@"nil predicate format string."];
    struct reader reader = {.format = format};
    @try {
        cut(&reader, arguments);
        id made = read(&reader);
        if (!made || reader.at != reader.count) wrong(&reader, reader.tokens[reader.furthest].at);
        return made;
    } @finally { free(reader.tokens); }
}
NSPredicate *_NSParsePredicate(NSString *format, struct arguments arguments) {
    return parse(format, arguments, (id(*)(struct reader *))read_or);
}
NSExpression *_NSParseExpression(NSString *format, struct arguments arguments) {
    return parse(format, arguments, (id(*)(struct reader *))read_expression);
}
