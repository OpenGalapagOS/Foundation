// SPDX-License-Identifier: Apache-2.0
// Links, phone numbers and dates in a text. Each kind has expressions that say how it may be written.
#import "common.h"

// A text where an expression matched, and its groups.
@interface NSTextCheckingResult (groups)
- (NSString *)_group:(NSUInteger)index in:(NSString *)text;
@end
@implementation NSTextCheckingResult (groups)
- (NSString *)_group:(NSUInteger)index in:(NSString *)text {
    NSRange range = index < self.numberOfRanges ? [self rangeAtIndex:index] : NSMakeRange(NSNotFound, 0);
    return range.location == NSNotFound ? nil : [text substringWithRange:range];
}
@end

static NSRegularExpression *expression(NSString *pattern) {
    NSError *error = nil;
    NSRegularExpression *made = [[NSRegularExpression alloc] initWithPattern:pattern
                                                                     options:NSRegularExpressionCaseInsensitive
                                                                       error:&error];
    if (!made) [NSException raise:NSInternalInconsistencyException format:@"%@: %@", pattern, error];
    return made;
}
// Made once, when the first text is looked through.
#define EXPRESSION(pattern) \
    ({ \
        static NSRegularExpression *its; \
        static dispatch_once_t once; \
        dispatch_once(&once, ^{ its = expression(pattern); }); \
        its; \
    })

#pragma mark Links

// The last parts of names without a scheme. With others a word and a full stop would be a link too often.
#define ENDS \
    @"(?:com|org|net|edu|gov|mil|int|info|biz|io|dev|app|ai|me|tv|xyz|site|online|store|blog|cloud|page|" \
    @"kr|jp|cn|tw|hk|us|uk|ca|au|nz|de|fr|it|es|nl|be|ch|at|se|no|dk|fi|pl|pt|ie|eu|in|br|mx|ru|sg|co)"
#define PART @"[\\p{L}\\p{N}](?:[\\p{L}\\p{N}-]{0,61}[\\p{L}\\p{N}])?"
#define PATH @"(?:[/?#][^\\s<>\"\u201c\u201d\u2018\u2019\u300c\u300d]*)?"

// A full stop or a bracket after a link is the sentence's.
static NSRange without_end(NSString *text, NSRange range) {
    while (range.length > 1) {
        unichar last = [text characterAtIndex:NSMaxRange(range) - 1];
        if (last == ')' || last == ']' || last == '}') {
            unichar first = last == ')' ? '(' : last == ']' ? '[' : '{';
            NSInteger open = 0;
            for (NSUInteger at = range.location; at < NSMaxRange(range); at++) {
                unichar one = [text characterAtIndex:at];
                open += one == first ? 1 : one == last ? -1 : 0;
            }
            if (open >= 0) break;
        } else if (!strchr(".,;:!?'*_~", last < 0x80 ? (char)last : 'a') && last != 0x3002 && last != 0xff0c) {
            break;
        }
        range.length--;
    }
    return range;
}
static void find_links(NSString *text, NSRange range, NSMutableArray *all) {
    NSRegularExpression *whole =
        EXPRESSION(@"\\b(?:[a-z][a-z0-9+.-]{1,20}://[^\\s<>\"\u201c\u201d]+|mailto:[^\\s<>\"]+)");
    for (NSTextCheckingResult *one in [whole matchesInString:text options:0 range:range]) {
        NSRange its = without_end(text, one.range);
        NSURL *url = [NSURL URLWithString:[text substringWithRange:its]];
        if (url) [all addObject:[NSTextCheckingResult linkCheckingResultWithRange:its URL:url]];
    }
    NSRegularExpression *mail =
        EXPRESSION(@"(?<![\\w.%+-])[a-z0-9_%+-]+(?:\\.[a-z0-9_%+-]+)*@(?:[a-z0-9-]+\\.)+[a-z]{2,24}(?![a-z0-9-])");
    for (NSTextCheckingResult *one in [mail matchesInString:text options:0 range:range]) {
        NSURL *url = [NSURL URLWithString:[@"mailto:" stringByAppendingString:[text substringWithRange:one.range]]];
        if (url) [all addObject:[NSTextCheckingResult linkCheckingResultWithRange:one.range URL:url]];
    }
    NSRegularExpression *bare = EXPRESSION(@"(?<![\\w@./-])(?:www\\.(?:" PART @"\\.)*[a-z]{2,24}|(?:" PART @"\\.)+" ENDS
                                           @")(?![a-z0-9-])(?::[0-9]{1,5})?" PATH);
    for (NSTextCheckingResult *one in [bare matchesInString:text options:0 range:range]) {
        NSRange its = without_end(text, one.range);
        NSURL *url = [NSURL URLWithString:[@"http://" stringByAppendingString:[text substringWithRange:its]]];
        if (url.host) [all addObject:[NSTextCheckingResult linkCheckingResultWithRange:its URL:url]];
    }
}

#pragma mark Phone numbers

static void find_numbers(NSString *text, NSRange range, NSMutableArray *all) {
    NSRegularExpression *number =
        EXPRESSION(@"(?<![\\w.+/-])(?:"
                   // In parts, with the country or the area first.
                   @"(?:\\+[0-9]{1,3}[ .-]?)?(?:\\([0-9]{1,4}\\)[ .-]?|[0-9]{1,4}[ .-])[0-9]{3,4}[ .-][0-9]{4}"
                   // The numbers of firms in Korea, those without an area, and those in one piece.
                   @"|1[568][0-9]{2}-[0-9]{4}|[0-9]{3}-[0-9]{4}|\\+[0-9]{8,15}|01[016789][0-9]{7,8}"
                   @")(?![\\w/-]|\\.[0-9])");
    for (NSTextCheckingResult *one in [number matchesInString:text options:0 range:range]) {
        [all addObject:[NSTextCheckingResult phoneNumberCheckingResultWithRange:one.range
                                                                    phoneNumber:[text substringWithRange:one.range]]];
    }
}

#pragma mark Dates

// A day, and the time of one. What is not said stays as it is.
struct moment {
    NSInteger year, month, day, hour, minute, second;
    NSTimeZone *zone;
};
enum { UNKNOWN = NSIntegerMax };
static const struct moment NO_MOMENT = {UNKNOWN, UNKNOWN, UNKNOWN, UNKNOWN, 0, 0, nil};

#define MONTHS \
    @"(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t(?:ember)?)?|" \
    @"oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\\.?"
#define DAYS @"(?:(?:mon|tue(?:s)?|wed(?:nes)?|thu(?:rs)?|fri|sat(?:ur)?|sun)(?:day)?\\.?,?\\s+)?"

static NSInteger number_of(NSString *text) { return text ? text.integerValue : UNKNOWN; }
static NSInteger place_of(NSString *text, NSArray<NSString *> *names) {
    for (NSUInteger at = 0; at < names.count; at++)
        if ([text.lowercaseString hasPrefix:names[at]]) return (NSInteger)at;
    return UNKNOWN;
}
static NSInteger month_of(NSString *text) {
    NSInteger place = place_of(
        text, @[ @"jan", @"feb", @"mar", @"apr", @"may", @"jun", @"jul", @"aug", @"sep", @"oct", @"nov", @"dec" ]);
    return place == UNKNOWN ? UNKNOWN : place + 1;
}
static BOOL is_day(const struct moment *it) {
    static const char lengths[] = {31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31};
    return it->month >= 1 && it->month <= 12 && it->day >= 1 && it->day <= lengths[it->month - 1];
}
static NSCalendar *calendar(void) {
    NSCalendar *its = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    its.timeZone = [NSTimeZone defaultTimeZone];
    return its;
}
// The day so many days from now.
static void set_day(struct moment *it, NSInteger days) {
    NSCalendar *its = calendar();
    NSDate *day = [its dateByAddingUnit:NSCalendarUnitDay value:days toDate:[NSDate date] options:0];
    NSDateComponents *parts = [its components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                     fromDate:day];
    it->year = parts.year;
    it->month = parts.month;
    it->day = parts.day;
}

// The day that begins at a place, and how long its text is. 0 for none.
static NSUInteger read_day(NSString *text, NSRange range, struct moment *it) {
    NSTextCheckingResult *one;
#define READS(pattern) (one = [EXPRESSION(pattern) firstMatchInString:text options:NSMatchingAnchored range:range])
#define GROUP(index) [one _group:index in:text]
    if (READS(@"([0-9]{4})([-./])\\s?([0-9]{1,2})\\2\\s?([0-9]{1,2})(?![0-9])")) {
        it->year = number_of(GROUP(1));
        it->month = number_of(GROUP(3));
        it->day = number_of(GROUP(4));
    } else if (READS(@"(?:([0-9]{4})\ub144\\s*)?([0-9]{1,2})\uc6d4\\s*([0-9]{1,2})\uc77c"
                     @"(?:\\s*\\([\uc6d4\ud654\uc218\ubaa9\uae08\ud1a0\uc77c]\\)|\\s*[\uc6d4\ud654\uc218\ubaa9\uae08"
                     @"\ud1a0\uc77c]\uc694\uc77c)?")) {
        it->year = number_of(GROUP(1));
        it->month = number_of(GROUP(2));
        it->day = number_of(GROUP(3));
    } else if (READS(DAYS MONTHS @"\\s+([0-9]{1,2})(?:st|nd|rd|th)?(?![0-9:])(?:,?\\s+([0-9]{4})(?![0-9:]))?")) {
        it->month = month_of(GROUP(1));
        it->day = number_of(GROUP(2));
        it->year = number_of(GROUP(3));
    } else if (READS(DAYS @"([0-9]{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?" MONTHS
                          @"(?![a-z])(?:,?\\s+([0-9]{4})(?![0-9:]))?")) {
        it->day = number_of(GROUP(1));
        it->month = month_of(GROUP(2));
        it->year = number_of(GROUP(3));
    } else if (READS(@"([0-9]{1,2})/([0-9]{1,2})/([0-9]{4}|[0-9]{2})(?![0-9/])")) {
        NSString *order = [NSDateFormatter dateFormatFromTemplate:@"Md" options:0 locale:[NSLocale currentLocale]];
        BOOL month_first = [order rangeOfString:@"M"].location < [order rangeOfString:@"d"].location;
        it->month = number_of(GROUP(month_first ? 1 : 2));
        it->day = number_of(GROUP(month_first ? 2 : 1));
        it->year = number_of(GROUP(3));
        if (it->year < 100) it->year += 2000;
    } else if (READS(@"(today|tonight|tomorrow|yesterday)(?![a-z])|(\uc624\ub298|\ub0b4\uc77c|\ubaa8\ub808|"
                     @"\uc5b4\uc81c)")) {
        NSInteger days = place_of(GROUP(1) ?: GROUP(2), @[ @"yesterday", @"today", @"tomorrow" ]);
        if (days == UNKNOWN)
            days = place_of(GROUP(2), @[ @"\uc5b4\uc81c", @"\uc624\ub298", @"\ub0b4\uc77c", @"\ubaa8\ub808" ]);
        set_day(it, days == UNKNOWN ? 0 : days - 1);
        if ([GROUP(1).lowercaseString isEqual:@"tonight"]) it->hour = 20;
    } else if (READS(@"(next\\s+)?(sun|mon|tues|wednes|thurs|fri|satur)day(?![a-z])|"
                     @"(\ub2e4\uc74c\\s?\uc8fc\\s*)?([\uc77c\uc6d4\ud654\uc218\ubaa9\uae08\ud1a0])\uc694\uc77c")) {
        NSInteger wanted =
            GROUP(2) ? place_of(GROUP(2), @[ @"sun", @"mon", @"tue", @"wed", @"thu", @"fri", @"sat" ])
                     : (NSInteger)[@"\uc77c\uc6d4\ud654\uc218\ubaa9\uae08\ud1a0" rangeOfString:GROUP(4)].location;
        NSInteger today = [calendar() component:NSCalendarUnitWeekday fromDate:[NSDate date]] - 1;
        NSInteger days = (wanted - today + 7) % 7;
        if (GROUP(1) && days == 0) days = 7;
        // The next week begins on Monday.
        if (GROUP(3)) days = (wanted + 6) % 7 + 7 - (today + 6) % 7;
        set_day(it, days);
    } else {
        return 0;
    }
    return it->day != UNKNOWN && is_day(it) ? one.range.length : 0;
}
static NSUInteger read_time(NSString *text, NSRange range, struct moment *it) {
    NSTextCheckingResult *one;
    NSString *half;
    NSInteger hour, minute = 0, second = 0;
    if (READS(
            @"(\uc624\uc804|\uc624\ud6c4)?\\s*([0-9]{1,2})\uc2dc(?!\uac04)(?:\\s*([0-9]{1,2})\ubd84|\\s*(\ubc18))?")) {
        half = [GROUP(1) isEqual:@"\uc624\ud6c4"] ? @"p" : GROUP(1) ? @"a" : nil;
        hour = number_of(GROUP(2));
        minute = GROUP(3) ? number_of(GROUP(3)) : GROUP(4) ? 30 : 0;
    } else if (READS(@"([0-9]{1,2}):([0-9]{2})(?::([0-9]{2})(?:\\.[0-9]+)?)?(?![0-9:])"
                     @"(?:\\s?([ap])\\.?m\\b\\.?)?(?:\\s?(z\\b|[+-][0-9]{2}:?[0-9]{2}))?")) {
        half = GROUP(4).lowercaseString;
        hour = number_of(GROUP(1));
        minute = number_of(GROUP(2));
        second = GROUP(3) ? number_of(GROUP(3)) : 0;
        NSString *zone = [GROUP(5) stringByReplacingOccurrencesOfString:@":" withString:@""];
        if (zone) {
            NSInteger away = zone.length > 1 ? [zone substringFromIndex:1].integerValue : 0;
            NSInteger seconds = (away / 100 * 60 + away % 100) * 60;
            it->zone = [NSTimeZone timeZoneForSecondsFromGMT:[zone hasPrefix:@"-"] ? -seconds : seconds];
        }
    } else if (READS(@"([0-9]{1,2})\\s?([ap])\\.?m\\b\\.?")) {
        hour = number_of(GROUP(1));
        half = GROUP(2).lowercaseString;
    } else if (READS(@"(noon|midnight)(?![a-z])")) {
        half = nil;
        hour = [GROUP(1).lowercaseString isEqual:@"noon"] ? 12 : 0;
    } else {
        return 0;
    }
    if (half && (hour < 1 || hour > 12)) return 0;
    if (half) hour = hour % 12 + ([half isEqual:@"p"] ? 12 : 0);
    if (hour > 24 || minute > 59 || second > 60) return 0;
    it->hour = hour;
    it->minute = minute;
    it->second = second;
    return one.range.length;
}
// What may stand between a day and a time, in either order.
static NSUInteger read_between(NSString *text, NSRange range) {
    return [EXPRESSION(@"T(?=[0-9])|,?\\s*(?:(?:at|on|around)\\s+)?|\uc5d0\\s*") firstMatchInString:text
                                                                                            options:NSMatchingAnchored
                                                                                              range:range]
        .range.length;
}
static NSDate *date_of(struct moment it) {
    NSDateComponents *parts = [[NSDateComponents new] autorelease];
    NSCalendar *its = calendar();
    if (it.zone) its.timeZone = it.zone;
    struct moment today = NO_MOMENT;
    set_day(&today, 0);
    parts.year = it.year == UNKNOWN ? today.year : it.year;
    parts.month = it.day == UNKNOWN ? today.month : it.month;
    parts.day = it.day == UNKNOWN ? today.day : it.day;
    // A day without a time is its middle, which is the same day for most of the world.
    parts.hour = it.hour == UNKNOWN ? 12 : it.hour;
    parts.minute = it.minute;
    parts.second = it.second;
    return [its dateFromComponents:parts];
}
static void find_dates(NSString *text, NSRange range, NSMutableArray *all) {
    // Where a day or a time may begin: at a digit or a letter that does not go on from another.
    NSRegularExpression *start = EXPRESSION(@"(?<![\\p{L}\\p{N}:./+-])(?=[0-9a-z\uac00-\ud7a3])");
    __block NSUInteger from = range.location;
    [start enumerateMatchesInString:text
                            options:0
                              range:range
                         usingBlock:^(NSTextCheckingResult *one, NSMatchingFlags flags, BOOL *stop) {
                             NSUInteger at = one.range.location;
                             if (at < from) return;
                             struct moment its = NO_MOMENT;
#define REST(place) NSMakeRange(place, NSMaxRange(range) - (place))
                             NSUInteger end = at + read_day(text, REST(at), &its);
                             if (end > at) {
                                 NSUInteger next = end + read_between(text, REST(end));
                                 NSUInteger more = read_time(text, REST(next), &its);
                                 if (more) end = next + more;
                             } else {
                                 its = NO_MOMENT;
                                 end = at + read_time(text, REST(at), &its);
                                 if (end == at) return;
                                 NSUInteger next = end + read_between(text, REST(end));
                                 struct moment day = its;
                                 NSUInteger more = read_day(text, REST(next), &day);
                                 if (more) {
                                     end = next + more;
                                     day.hour = its.hour;
                                     its = day;
                                 }
                             }
                             NSDate *date = date_of(its);
                             if (date) {
                                 NSRange whole = NSMakeRange(at, end - at);
                                 [all addObject:its.zone ? [NSTextCheckingResult dateCheckingResultWithRange:whole
                                                                                                        date:date
                                                                                                    timeZone:its.zone
                                                                                                    duration:0]
                                                         : [NSTextCheckingResult dateCheckingResultWithRange:whole
                                                                                                        date:date]];
                                 from = end;
                             }
                         }];
}

@implementation NSDataDetector {
    NSTextCheckingTypes _types;
}
+ (NSDataDetector *)dataDetectorWithTypes:(NSTextCheckingTypes)types error:(NSError **)error {
    return [[[self alloc] initWithTypes:types error:error] autorelease];
}
- (instancetype)initWithTypes:(NSTextCheckingTypes)types error:(NSError **)error {
    if (!(types & NSTextCheckingAllSystemTypes)) {
        [self release];
        if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSFormattingError userInfo:nil];
        return nil;
    }
    // The pattern is never used: what it finds is more than one expression can say.
    if ((self = [super initWithPattern:@"(?!)" options:0 error:error])) _types = types;
    return self;
}
- (instancetype)initWithPattern:(NSString *)pattern options:(NSRegularExpressionOptions)how error:(NSError **)error {
    return [self initWithTypes:0 error:error];
}
- (NSTextCheckingTypes)checkingTypes {
    return _types;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeInt64:(int64_t)_types forKey:@"NSTypes"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    return [self initWithTypes:(NSTextCheckingTypes)[coder decodeInt64ForKey:@"NSTypes"] error:NULL];
}
- (NSUInteger)hash {
    return (NSUInteger)_types;
}
- (BOOL)isEqual:(id)other {
    return [other isKindOfClass:[NSDataDetector class]] && ((NSDataDetector *)other)->_types == _types;
}
- (NSString *)description {
    return [NSString stringWithFormat:@"<%@: %p>{%llu}", [self class], self, _types];
}
// All other messages that look for something come to this one.
- (void)enumerateMatchesInString:(NSString *)string
                         options:(NSMatchingOptions)options
                           range:(NSRange)range
                      usingBlock:(void (^)(NSTextCheckingResult *, NSMatchingFlags, BOOL *))block {
    CHECK(string && block, "there is no string, or no block");
    CHECK_RANGE(range, string.length);
    NSMutableArray<NSTextCheckingResult *> *all = [NSMutableArray array];
    if (_types & NSTextCheckingTypeLink) find_links(string, range, all);
    if (_types & NSTextCheckingTypeDate) find_dates(string, range, all);
    if (_types & NSTextCheckingTypePhoneNumber) find_numbers(string, range, all);
    // In their order. Of two that share a letter the first counts, or the longer one.
    [all sortWithOptions:NSSortStable
         usingComparator:^(NSTextCheckingResult *one, NSTextCheckingResult *other) {
             NSRange a = one.range, b = other.range;
             if (a.location != b.location) return a.location < b.location ? NSOrderedAscending : NSOrderedDescending;
             return a.length == b.length  ? NSOrderedSame
                    : a.length > b.length ? NSOrderedAscending
                                          : NSOrderedDescending;
         }];
    NSUInteger from = range.location;
    BOOL stop = NO;
    for (NSTextCheckingResult *one in all) {
        if (one.range.location < from) continue;
        if (options & NSMatchingAnchored && one.range.location != from) break;
        from = NSMaxRange(one.range);
        block(one, 0, &stop);
        if (stop) return;
    }
    if (options & NSMatchingReportCompletion) block(nil, NSMatchingCompleted, &stop);
}
@end
