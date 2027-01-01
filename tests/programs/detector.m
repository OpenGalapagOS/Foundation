// SPDX-License-Identifier: Apache-2.0
// Links, phone numbers and dates in texts.
#include <bench.h>
#import <Foundation/Foundation.h>

// All that is found, as "[the text|what it is]".
static NSString *found(NSTextCheckingTypes types, NSString *text) {
    NSDataDetector *detector = [NSDataDetector dataDetectorWithTypes:types error:NULL];
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd HH:mm:ss";
    NSMutableString *all = [NSMutableString string];
    [detector enumerateMatchesInString:text
                               options:0
                                 range:NSMakeRange(0, text.length)
                            usingBlock:^(NSTextCheckingResult *one, NSMatchingFlags flags, BOOL *stop) {
                                NSString *what = one.URL.absoluteString ?: one.phoneNumber;
                                [all appendFormat:@"[%@|%@]", [text substringWithRange:one.range],
                                                  what ?: [formatter stringFromDate:one.date]];
                            }];
    return all;
}
#define FINDS(types, text, wanted) \
    do { \
        NSString *is_ = found(types, text); \
        if (![is_ isEqual:wanted]) printf("%d: %s\n", __LINE__, is_.UTF8String); \
    } while (0)

static void links(void) {
    NSTextCheckingTypes link = NSTextCheckingTypeLink;
    FINDS(link, @"See https://example.org/a_(b)?c=1#d.",
          @"[https://example.org/a_(b)?c=1#d|https://example.org/a_(b)?c=1#d]");
    FINDS(link, @"(www.example.com), or example.co.kr/place!",
          @"[www.example.com|http://www.example.com][example.co.kr/place|http://example.co.kr/place]");
    FINDS(link, @"Write to first.last@mail.example.com, not @me.",
          @"[first.last@mail.example.com|mailto:first.last@mail.example.com]");
    FINDS(link, @"주소는 https://example.kr/길 입니다. example.com에서 보세요.",
          @"[https://example.kr/길|https://example.kr/%EA%B8%B8][example.com|http://example.com]");
    FINDS(link, @"No link: e.g. this.that, 3.14, file.txt, a.b and 1.2.3.", @"");
    FINDS(link, @"app://open/it and ftp://x.org/", @"[app://open/it|app://open/it][ftp://x.org/|ftp://x.org/]");
}

static void numbers(void) {
    NSTextCheckingTypes phone = NSTextCheckingTypePhoneNumber;
    FINDS(phone, @"010-1234-5678, 02 123 4567; +82 10-1234-5678.",
          @"[010-1234-5678|010-1234-5678][02 123 4567|02 123 4567][+82 10-1234-5678|+82 10-1234-5678]");
    FINDS(phone, @"(415) 555-0123 or 415.555.0123 or 1588-1234",
          @"[(415) 555-0123|(415) 555-0123][415.555.0123|415.555.0123][1588-1234|1588-1234]");
    FINDS(phone, @"2027-01-02, 192.168.100.1000, 12345678901234567890, 3/4/2027, 10.5", @"");
}

static void dates(void) {
    NSTextCheckingTypes date = NSTextCheckingTypeDate;
    FINDS(date, @"From 2027-03-04 to 2027.3.5, and 2027-03-04T05:06:07 once.",
          @"[2027-03-04|2027-03-04 12:00:00][2027.3.5|2027-03-05 12:00:00][2027-03-04T05:06:07|2027-03-04 05:06:07]");
    FINDS(date, @"2027년 3월 4일(목) 오후 3시 30분에 만나요. 2027년 12월 25일은 쉽니다.",
          @"[2027년 3월 4일(목) 오후 3시 30분|2027-03-04 15:30:00][2027년 12월 25일|2027-12-25 12:00:00]");
    FINDS(date, @"On Thursday, March 4, 2027 at 3:30 PM, or 5th of May 2027.",
          @"[Thursday, March 4, 2027 at 3:30 PM|2027-03-04 15:30:00][5th of May 2027|2027-05-05 12:00:00]");
    FINDS(date, @"9am, Apr 1, 2027; midnight on 2 Jan 2027",
          @"[9am, Apr 1, 2027|2027-04-01 09:00:00][midnight on 2 Jan 2027|2027-01-02 00:00:00]");
    FINDS(date, @"Maybe 13 months, 2027-02-31, 25:00 and 3시간 or version 1.2.3", @"");
    FINDS(date, @"2027-03-04 05:06+09:00", @"[2027-03-04 05:06+09:00|2027-03-03 20:06:00]");

    // Days by where they are from today.
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSDataDetector *detector = [NSDataDetector dataDetectorWithTypes:date error:NULL];
    NSDate * (^first)(NSString *) = ^(NSString *text) {
        return [detector firstMatchInString:text options:0 range:NSMakeRange(0, text.length)].date;
    };
    CHECK([calendar isDateInToday:first(@"오늘")] && [calendar isDateInTomorrow:first(@"tomorrow at 5pm")]);
    CHECK([calendar isDateInTomorrow:first(@"내일 오전 9시")] && [calendar isDateInYesterday:first(@"yesterday")]);
    CHECK([calendar component:NSCalendarUnitHour fromDate:first(@"tomorrow at 5pm")] == 17);
    CHECK([calendar component:NSCalendarUnitWeekday fromDate:first(@"see you Friday")] == 6);
    CHECK([calendar component:NSCalendarUnitWeekday fromDate:first(@"금요일에 봐요")] == 6);
    NSTimeInterval away = [first(@"다음 주 월요일") timeIntervalSinceNow] / 86400;
    CHECK(away > 0 && away < 8 && [calendar component:NSCalendarUnitWeekday fromDate:first(@"다음 주 월요일")] == 2);
}

int bench_main(void) {
    @autoreleasepool {
        links();
        numbers();
        dates();
        NSString *text = @"Call 010-1234-5678 on 2027-03-04, see example.com.";
        FINDS(NSTextCheckingAllTypes, text,
              @"[010-1234-5678|010-1234-5678][2027-03-04|2027-03-04 12:00:00]"
              @"[example.com|http://example.com]");
        NSError *error = nil;
        CHECK(![NSDataDetector dataDetectorWithTypes:0 error:&error] && error);
        NSDataDetector *detector = [NSDataDetector dataDetectorWithTypes:NSTextCheckingTypeLink error:NULL];
        CHECK(detector.checkingTypes == NSTextCheckingTypeLink);
        CHECK([detector numberOfMatchesInString:text options:0 range:NSMakeRange(0, 20)] == 0);
        NSTextCheckingResult *one = [detector firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
        CHECK(one.resultType == NSTextCheckingTypeLink && !one.date && !one.phoneNumber);
        NSData *data = [NSKeyedArchiver archivedDataWithRootObject:one requiringSecureCoding:YES error:&error];
        CHECK([[NSKeyedUnarchiver unarchivedObjectOfClass:[NSTextCheckingResult class] fromData:data
                                                    error:NULL] isEqual:one]);
        CHECK([[one resultByAdjustingRangesWithOffset:3].URL isEqual:one.URL]);
    }
    return 0;
}
