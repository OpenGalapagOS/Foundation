// SPDX-License-Identifier: Apache-2.0
// JSON, read and written.
#import "common.h"
#include <xlocale.h>

enum { DEEPEST = 512 };

#pragma mark Reading

struct reading {
    const char *start, *at, *end;
    NSJSONReadingOptions options;
    int depth;
    const char *why; // What is wrong, at `at`.
};
#define JSON5 (its->options & NSJSONReadingJSON5Allowed)
static id complain(struct reading *its, const char *why) {
    if (!its->why) its->why = why;
    return nil;
}
static BOOL starts(struct reading *its, const char *text) {
    size_t length = strlen(text);
    return (size_t)(its->end - its->at) >= length && !memcmp(its->at, text, length);
}
static void skip(struct reading *its) {
    while (its->at < its->end) {
        char one = *its->at;
        if (one == ' ' || one == '\n' || one == '\r' || one == '\t') {
            its->at++;
        } else if (JSON5 && (one == '\v' || one == '\f')) {
            its->at++;
        } else if (JSON5 && starts(its, "\xc2\xa0")) {
            its->at += 2;
        } else if (JSON5 && starts(its, "//")) {
            while (its->at < its->end && *its->at != '\n' && *its->at != '\r') its->at++;
        } else if (JSON5 && starts(its, "/*")) {
            const char *begin = its->at;
            for (its->at += 2; its->at < its->end && !starts(its, "*/");) its->at++;
            if (its->at == its->end) {
                its->at = begin;
                complain(its, "Unterminated comment");
                return;
            }
            its->at += 2;
        } else {
            return;
        }
    }
}

static int hex_digits(struct reading *its, int count) {
    int value = 0;
    if (its->end - its->at < count) return -1;
    for (int one = 0; one < count; one++) {
        int digit = digittoint(its->at[one]);
        if (!isxdigit((unsigned char)its->at[one])) return -1;
        value = 16 * value + digit;
    }
    its->at += count;
    return value;
}
static char *put(char *to, unsigned code) {
    if (code < 0x80) {
        *to++ = (char)code;
    } else if (code < 0x800) {
        *to++ = (char)(0xc0 | code >> 6);
        *to++ = (char)(0x80 | (code & 0x3f));
    } else if (code < 0x10000) {
        *to++ = (char)(0xe0 | code >> 12);
        *to++ = (char)(0x80 | (code >> 6 & 0x3f));
        *to++ = (char)(0x80 | (code & 0x3f));
    } else {
        *to++ = (char)(0xf0 | code >> 18);
        *to++ = (char)(0x80 | (code >> 12 & 0x3f));
        *to++ = (char)(0x80 | (code >> 6 & 0x3f));
        *to++ = (char)(0x80 | (code & 0x3f));
    }
    return to;
}
// Text with one reference for the caller.
static NSString *text_of(struct reading *its, const char *bytes, size_t length, BOOL leaf) {
    Class class = leaf && (its->options & NSJSONReadingMutableLeaves) ? [NSMutableString class] : [NSString class];
    NSString *text = [[class alloc] initWithBytes:bytes length:length encoding:NSUTF8StringEncoding];
    return text ? text : complain(its, "Unable to convert data to string");
}
static NSString *read_string(struct reading *its, BOOL leaf) {
    const char *begin = its->at, quote = *its->at++, *plain = its->at;
    while (its->at < its->end && *its->at != quote && *its->at != '\\' && (unsigned char)*its->at >= 0x20) its->at++;
    if (its->at < its->end && *its->at == quote) return text_of(its, plain, (size_t)(its->at++ - plain), leaf);

    // It has something that stands for something else, which is never longer than what is written.
    const char *last = its->at;
    while (last < its->end && *last != quote) last += *last == '\\' ? 2 : 1;
    if (last >= its->end) {
        its->at = begin;
        return complain(its, "Unterminated string");
    }
    char *room = malloc((size_t)(last - plain) + 4), *to = room + (its->at - plain);
    memcpy(room, plain, (size_t)(its->at - plain));
    while (*its->at != quote) {
        char one = *its->at;
        if ((unsigned char)one < 0x20 && !(JSON5 && one == '\t')) {
            complain(its, "Unescaped control character");
            break;
        }
        if (one != '\\') {
            *to++ = one;
            its->at++;
            continue;
        }
        const char *from = its->at;
        one = its->at[1];
        its->at += 2;
        static const char *const names = "\"\\/bfnrt", *const meant = "\"\\/\b\f\n\r\t";
        const char *known = one ? strchr(names, one) : NULL;
        if (known) {
            *to++ = meant[known - names];
        } else if (one == 'u') {
            int code = hex_digits(its, 4), low = 0;
            if (code >= 0xd800 && code < 0xdc00 && starts(its, "\\u")) {
                its->at += 2;
                low = hex_digits(its, 4);
                code = low >= 0xdc00 && low < 0xe000 ? 0x10000 + ((code - 0xd800) << 10) + low - 0xdc00 : -1;
            } else if (code >= 0xd800 && code < 0xe000) {
                code = -1;
            }
            if (code < 0) {
                its->at = from;
                complain(its, "Invalid unicode escape sequence");
                break;
            }
            to = put(to, (unsigned)code);
        } else if (JSON5 && one == 'x') {
            int code = hex_digits(its, 2);
            if (code < 0) {
                its->at = from;
                complain(its, "Invalid hexadecimal escape sequence");
                break;
            }
            to = put(to, (unsigned)code);
        } else if (JSON5 && (one == '\n' || one == '\r')) {
            // The text goes on in the next line.
            if (one == '\r' && *its->at == '\n') its->at++;
        } else if (JSON5 && (one == 'v' || one == '0')) {
            *to++ = one == 'v' ? '\v' : 0;
        } else if (JSON5 && !isdigit((unsigned char)one)) {
            *to++ = one;
        } else {
            its->at = from;
            complain(its, "Invalid escape sequence");
            break;
        }
    }
    NSString *text = its->why ? nil : text_of(its, room, (size_t)(to - room), leaf);
    its->at++;
    free(room);
    return text;
}

static NSNumber *read_number(struct reading *its) {
    const char *begin = its->at, *at = its->at, *end = its->end;
#define DIGITS() \
    const char *first = at; \
    while (at < end && isdigit((unsigned char)*at)) at++; \
    size_t count = (size_t)(at - first)
    BOOL minus = *at == '-', whole = YES;
    if (minus || (JSON5 && *at == '+')) at++;
    its->at = at;
    if (JSON5 && (starts(its, "Infinity") || starts(its, "NaN"))) {
        BOOL none = *at == 'N';
        its->at += none ? 3 : 8;
        return [[NSNumber alloc] initWithDouble:none ? NAN : minus ? -INFINITY : INFINITY];
    }
    if (JSON5 && (starts(its, "0x") || starts(its, "0X"))) {
        unsigned long long value = 0;
        const char *digit = at + 2;
        for (; digit < end && isxdigit((unsigned char)*digit); digit++)
            value = 16 * value + (unsigned)digittoint(*digit);
        if (digit == at + 2) return complain(its, "Invalid number");
        its->at = digit;
        return minus ? [[NSNumber alloc] initWithLongLong:-(long long)value]
                     : [[NSNumber alloc] initWithUnsignedLongLong:value];
    }
    its->at = begin;
    {
        DIGITS();
        if (count > 1 && *first == '0') return complain(its, "Number with leading zero");
        if (!count && !(JSON5 && at < end && *at == '.')) return complain(its, "Number without digits");
    }
    if (at < end && *at == '.') {
        at++;
        whole = NO;
        DIGITS();
        if (!count && !(JSON5 && isdigit((unsigned char)at[-2]))) return complain(its, "Number without fraction");
    }
    if (at < end && (*at == 'e' || *at == 'E')) {
        at++;
        whole = NO;
        if (at < end && (*at == '+' || *at == '-')) at++;
        DIGITS();
        if (!count) return complain(its, "Number without exponent");
    }
#undef DIGITS
    its->at = at;
    // `strtod` needs an end that is not of the number.
    char room[64], *text = room;
    size_t length = (size_t)(at - begin);
    if (length >= sizeof(room)) text = malloc(length + 1);
    memcpy(text, begin, length);
    text[length] = 0;
    NSNumber *number = nil;
    if (whole) {
        errno = 0;
        long long value = strtoll(text, NULL, 10);
        if (!errno) {
            number = [[NSNumber alloc] initWithLongLong:value];
        } else if (!minus) {
            errno = 0;
            unsigned long long large = strtoull(text, NULL, 10);
            if (!errno) number = [[NSNumber alloc] initWithUnsignedLongLong:large];
        }
    }
    if (!number) {
        double value = strtod_l(text, NULL, NULL);
        number = isfinite(value) ? [[NSNumber alloc] initWithDouble:value]
                                 : (its->at = begin, complain(its, "Number wound up as NaN"));
    }
    if (text != room) free(text);
    return number;
}

static id read_value(struct reading *its);
static NSString *read_key(struct reading *its) {
    if (its->at < its->end && (*its->at == '"' || (JSON5 && *its->at == '\''))) return read_string(its, NO);
    const char *begin = its->at;
    if (JSON5)
        while (its->at < its->end &&
               (isalnum((unsigned char)*its->at) || *its->at == '_' || *its->at == '$' || *its->at < 0))
            its->at++;
    if (its->at > begin && !isdigit((unsigned char)*begin)) return text_of(its, begin, (size_t)(its->at - begin), NO);
    its->at = begin;
    return complain(its, "No string key for value in object");
}
static id read_object(struct reading *its) {
    NSMutableDictionary *object = [NSMutableDictionary new];
    for (its->at++;; its->at++) {
        skip(its);
        if (its->at < its->end && *its->at == '}' && (![object count] || JSON5)) break;
        NSString *key = its->why ? nil : read_key(its);
        skip(its);
        if (key && !(its->at < its->end && *its->at == ':')) complain(its, "No value for key in object");
        id value = nil;
        if (!its->why) {
            its->at++;
            value = read_value(its);
        }
        if (value) [object setObject:value forKey:key];
        [key release];
        [value release];
        if (!value) goto wrong;
        skip(its);
        if (its->at < its->end && *its->at == '}') break;
        if (!(its->at < its->end && *its->at == ',')) {
            complain(its, "Badly formed object");
            goto wrong;
        }
    }
    its->at++;
    if (its->options & NSJSONReadingMutableContainers) return object;
    id fixed = [object copy];
    [object release];
    return fixed;
wrong:
    [object release];
    return nil;
}
static id read_array(struct reading *its) {
    NSMutableArray *array = [NSMutableArray new];
    for (its->at++;; its->at++) {
        skip(its);
        if (its->at < its->end && *its->at == ']' && (![array count] || JSON5)) break;
        id value = its->why ? nil : read_value(its);
        if (value) [array addObject:value];
        [value release];
        if (!value) goto wrong;
        skip(its);
        if (its->at < its->end && *its->at == ']') break;
        if (!(its->at < its->end && *its->at == ',')) {
            complain(its, "Badly formed array");
            goto wrong;
        }
    }
    its->at++;
    if (its->options & NSJSONReadingMutableContainers) return array;
    id fixed = [array copy];
    [array release];
    return fixed;
wrong:
    [array release];
    return nil;
}
static id read_value(struct reading *its) {
    skip(its);
    if (its->why) return nil;
    if (its->at == its->end) return complain(its, "Unexpected end of file");
    switch (*its->at) {
    case '{':
    case '[': {
        if (its->depth == DEEPEST) return complain(its, "Too many nested arrays or dictionaries");
        its->depth++;
        id value = *its->at == '{' ? read_object(its) : read_array(its);
        its->depth--;
        return value;
    }
    case '"': return read_string(its, YES);
    case '\'':
        if (JSON5) return read_string(its, YES);
        break;
    case 't':
        if (starts(its, "true")) return its->at += 4, (id)kCFBooleanTrue;
        break;
    case 'f':
        if (starts(its, "false")) return its->at += 5, (id)kCFBooleanFalse;
        break;
    case 'n':
        if (starts(its, "null")) return its->at += 4, (id)kCFNull;
        break;
    default:
        if (isdigit((unsigned char)*its->at) || *its->at == '-' || (JSON5 && strchr("+.IN", *its->at)))
            return read_number(its);
    }
    return complain(its, "Invalid value");
}

// The encoding, by the zeros among the first bytes. JSON starts with two characters of ASCII.
static NSStringEncoding encoding_of(const unsigned char *bytes, NSUInteger length, NSUInteger *mark) {
    *mark = 0;
    if (length >= 3 && !memcmp(bytes, "\xef\xbb\xbf", 3)) return *mark = 3, NSUTF8StringEncoding;
    if (length >= 4 && !memcmp(bytes, "\0\0\xfe\xff", 4)) return *mark = 4, NSUTF32BigEndianStringEncoding;
    if (length >= 4 && !memcmp(bytes, "\xff\xfe\0\0", 4)) return *mark = 4, NSUTF32LittleEndianStringEncoding;
    if (length >= 2 && !memcmp(bytes, "\xfe\xff", 2)) return *mark = 2, NSUTF16BigEndianStringEncoding;
    if (length >= 2 && !memcmp(bytes, "\xff\xfe", 2)) return *mark = 2, NSUTF16LittleEndianStringEncoding;
    if (length >= 4 && !bytes[0] && !bytes[1] && !bytes[2]) return NSUTF32BigEndianStringEncoding;
    if (length >= 4 && !bytes[1] && !bytes[2] && !bytes[3]) return NSUTF32LittleEndianStringEncoding;
    if (length >= 2 && !bytes[0]) return NSUTF16BigEndianStringEncoding;
    if (length >= 2 && !bytes[1]) return NSUTF16LittleEndianStringEncoding;
    return NSUTF8StringEncoding;
}

#pragma mark Writing

struct writing {
    NSMutableData *data;
    NSJSONWritingOptions options;
    int depth;
    const char *why;
};
static void say(struct writing *its, const char *text) { [its->data appendBytes:text length:strlen(text)]; }
static void new_line(struct writing *its) {
    if (!(its->options & NSJSONWritingPrettyPrinted)) return;
    say(its, "\n");
    for (int one = 0; one < its->depth; one++) say(its, "  ");
}
static void write_string(struct writing *its, NSString *string) {
    NSData *utf8 = [string dataUsingEncoding:NSUTF8StringEncoding];
    if (!utf8) {
        its->why = "Invalid characters in string";
        return;
    }
    const char *bytes = [utf8 bytes], *end = bytes + [utf8 length], *plain = bytes;
    say(its, "\"");
    for (; bytes < end; bytes++) {
        char escaped[8] = "";
        switch (*bytes) {
        case '"': strcpy(escaped, "\\\""); break;
        case '\\': strcpy(escaped, "\\\\"); break;
        case '/':
            if (!(its->options & NSJSONWritingWithoutEscapingSlashes)) strcpy(escaped, "\\/");
            break;
        case '\b': strcpy(escaped, "\\b"); break;
        case '\f': strcpy(escaped, "\\f"); break;
        case '\n': strcpy(escaped, "\\n"); break;
        case '\r': strcpy(escaped, "\\r"); break;
        case '\t': strcpy(escaped, "\\t"); break;
        default:
            if ((unsigned char)*bytes < 0x20) snprintf(escaped, sizeof(escaped), "\\u%04x", *bytes);
        }
        if (!*escaped) continue;
        [its->data appendBytes:plain length:(NSUInteger)(bytes - plain)];
        say(its, escaped);
        plain = bytes + 1;
    }
    [its->data appendBytes:plain length:(NSUInteger)(end - plain)];
    say(its, "\"");
}
static void write_number(struct writing *its, NSNumber *number) {
    char text[40];
    if ((id)number == (id)kCFBooleanTrue || (id)number == (id)kCFBooleanFalse)
        return say(its, (id)number == (id)kCFBooleanTrue ? "true" : "false");
    switch (*[number objCType]) {
    case 'f':
    case 'd': {
        // With as few digits as give the same number again.
        double value = [number doubleValue];
        if (!isfinite(value)) {
            its->why = isnan(value) ? "Invalid number value (NaN) in JSON write"
                                    : "Invalid number value (infinite) in JSON write";
            return;
        }
        for (int digits = 15; digits <= 17; digits++) {
            snprintf_l(text, sizeof(text), NULL, "%.*g", digits, value);
            if (strtod_l(text, NULL, NULL) == value) break;
        }
        break;
    }
    case 'Q': snprintf(text, sizeof(text), "%llu", [number unsignedLongLongValue]); break;
    default: snprintf(text, sizeof(text), "%lld", [number longLongValue]);
    }
    say(its, text);
}
static void write_value(struct writing *its, id value) {
    if ([value isKindOfClass:[NSString class]]) return write_string(its, value);
    if ([value isKindOfClass:[NSNumber class]]) return write_number(its, value);
    if (value == (id)kCFNull) return say(its, "null");
    BOOL object = [value isKindOfClass:[NSDictionary class]], first = YES;
    if (!object && ![value isKindOfClass:[NSArray class]]) {
        its->why = "Invalid type in JSON write";
        return;
    }
    if (its->depth == DEEPEST) {
        its->why = "Too many nested arrays or dictionaries";
        return;
    }
    say(its, object ? "{" : "[");
    its->depth++;
    id each = value;
    if (object && (its->options & NSJSONWritingSortedKeys))
        each = [[value allKeys] sortedArrayUsingComparator:^NSComparisonResult(id one, id other) {
            return [one compare:other
                        options:NSNumericSearch | NSCaseInsensitiveSearch | NSForcedOrderingSearch
                          range:NSMakeRange(0, [one length])
                         locale:[NSLocale systemLocale]];
        }];
    for (id one in each) {
        if (!first) say(its, ",");
        first = NO;
        new_line(its);
        if (object) {
            if (![one isKindOfClass:[NSString class]]) its->why = "Invalid (non-string) key in JSON dictionary";
            if (its->why) return;
            write_string(its, one);
            say(its, its->options & NSJSONWritingPrettyPrinted ? " : " : ":");
        }
        write_value(its, object ? [value objectForKey:one] : one);
        if (its->why) return;
    }
    its->depth--;
    if (first && (its->options & NSJSONWritingPrettyPrinted)) say(its, "\n");
    new_line(its);
    say(its, object ? "}" : "]");
}

@implementation NSJSONSerialization
+ (BOOL)isValidJSONObject:(id)object {
    if (![object isKindOfClass:[NSDictionary class]] && ![object isKindOfClass:[NSArray class]]) return NO;
    struct writing its = {[NSMutableData data]};
    write_value(&its, object);
    return !its.why;
}
+ (NSData *)dataWithJSONObject:(id)object options:(NSJSONWritingOptions)options error:(NSError **)error {
    CHECK(object, "there is no object");
    CHECK((options & NSJSONWritingFragmentsAllowed) || [object isKindOfClass:[NSDictionary class]] ||
              [object isKindOfClass:[NSArray class]],
          "Invalid top-level type in JSON write");
    struct writing its = {[NSMutableData data], options};
    write_value(&its, object);
    CHECK(!its.why, its.why);
    return its.data;
}
+ (NSInteger)writeJSONObject:(id)object
                    toStream:(NSOutputStream *)stream
                     options:(NSJSONWritingOptions)options
                       error:(NSError **)error {
    return _NSDataToStream([self dataWithJSONObject:object options:options error:error], stream, error);
}
+ (id)JSONObjectWithStream:(NSInputStream *)stream options:(NSJSONReadingOptions)options error:(NSError **)error {
    NSData *data = _NSDataOfStream(stream, error);
    return data ? [self JSONObjectWithData:data options:options error:error] : nil;
}
+ (id)JSONObjectWithData:(NSData *)data options:(NSJSONReadingOptions)options error:(NSError **)error {
    CHECK(data, "there is no data");
    NSUInteger mark, length = [data length];
    NSStringEncoding encoding = encoding_of([data bytes], length, &mark);
    if (encoding != NSUTF8StringEncoding) {
        NSString *text = [[NSString alloc] initWithBytes:(const char *)[data bytes] + mark
                                                  length:length - mark
                                                encoding:encoding];
        data = [text dataUsingEncoding:NSUTF8StringEncoding];
        [text release];
        length = [data length];
        mark = 0;
    }
    const char *bytes = [data bytes];
    struct reading its = {bytes, bytes + mark, bytes + length, options};
    BOOL bare = NO;
    if (options & NSJSONReadingTopLevelDictionaryAssumed) {
        skip(&its);
        bare = its.at < its.end && *its.at != '{';
    }
    if (bare) {
        // The braces around it all are only thought.
        NSMutableData *whole = [NSMutableData dataWithBytes:"{" length:1];
        [whole appendBytes:bytes + mark length:length - mark];
        [whole appendBytes:"}" length:1];
        bytes = [whole bytes];
        its.start = its.at = bytes;
        its.end = bytes + [whole length];
    }
    id value = [read_value(&its) autorelease];
    if (value) {
        skip(&its);
        if (its.at < its.end) complain(&its, "Garbage at end");
    }
    if (!its.why && !(options & NSJSONReadingFragmentsAllowed) && ![value isKindOfClass:[NSDictionary class]] &&
        ![value isKindOfClass:[NSArray class]]) {
        its.at = its.start;
        complain(&its, "JSON text did not start with array or object and option to allow fragments not set.");
    }
    if (!its.why) return value;
    if (!error) return nil;
    long line = 1;
    const char *begin = its.start;
    for (const char *one = its.start; one < its.at; one++)
        if (*one == '\n') {
            line++;
            begin = one + 1;
        }
    NSString *what =
        [NSString stringWithFormat:@"%s around line %ld, column %ld.", its.why, line, (long)(its.at - begin)];
    *error = [NSError
        errorWithDomain:NSCocoaErrorDomain
                   code:NSPropertyListReadCorruptError
               userInfo:@{NSDebugDescriptionErrorKey : what, @"NSJSONSerializationErrorIndex" : @(its.at - its.start)}];
    return nil;
}
@end
