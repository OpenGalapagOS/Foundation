// SPDX-License-Identifier: Apache-2.0
// Measurements, sizes of files, lengths of time and names of people as text.
#import <Foundation/Foundation.h>
#include <bench.h>

#define IS(one, other) \
    do { \
        id its_ = (one), expected_ = (other); \
        if (![its_ isEqual:expected_]) NSLog(@"line %d: %@ and not %@", __LINE__, its_, expected_); \
        CHECK([its_ isEqual:expected_]); \
    } while (0)
#define THROWS(what) \
    do { \
        BOOL thrown = NO; \
        @try { \
            (void)(what); \
        } @catch (NSException * exception) { thrown = YES; } \
        CHECK(thrown); \
    } while (0)

static NSMeasurement *of(double value, NSUnit *unit) {
    return [[NSMeasurement alloc] initWithDoubleValue:value unit:unit];
}
static BOOL near(double one, double other) { return fabs(one - other) <= fabs(other) * 1e-12; }

static void units(void) {
    CHECK(near([of(1, NSUnitLength.miles) measurementByConvertingToUnit:NSUnitLength.meters].doubleValue, 1609.34));
    CHECK(near([of(100, NSUnitTemperature.celsius) measurementByConvertingToUnit:NSUnitTemperature.kelvin].doubleValue,
               373.15));
    CHECK(fabs([of(212, NSUnitTemperature.fahrenheit) measurementByConvertingToUnit:NSUnitTemperature.celsius]
                   .doubleValue -
               100) < 1e-6);
    CHECK(near([of(1, NSUnitInformationStorage.kibibytes) measurementByConvertingToUnit:NSUnitInformationStorage.bytes]
                   .doubleValue,
               1024));
    double way = [of(50, NSUnitFuelEfficiency.milesPerGallon)
                     measurementByConvertingToUnit:NSUnitFuelEfficiency.litersPer100Kilometers]
                     .doubleValue;
    CHECK(near(way, 4.7043));
    CHECK([NSUnitConcentrationMass millimolesPerLiterWithGramsPerMole:18].converter);
    NSMeasurement *sum = [of(1, NSUnitLength.kilometers) measurementByAddingMeasurement:of(500, NSUnitLength.meters)];
    IS(sum, of(1500, NSUnitLength.meters));
    IS([of(3, NSUnitMass.grams) measurementBySubtractingMeasurement:of(1, NSUnitMass.grams)], of(2, NSUnitMass.grams));
    IS(of(1, NSUnitLength.kilometers), of(1000, NSUnitLength.meters));
    CHECK(of(1, NSUnitLength.kilometers).hash == of(1000, NSUnitLength.meters).hash);
    CHECK(![of(1, NSUnitLength.meters) canBeConvertedToUnit:NSUnitMass.grams]);
    THROWS([of(1, NSUnitLength.meters) measurementByConvertingToUnit:NSUnitMass.grams]);
    NSUnit *eggs = [[NSUnit alloc] initWithSymbol:@"eggs"];
    IS([of(2, eggs) measurementByAddingMeasurement:of(3, eggs)], of(5, eggs));
    CHECK(NSUnitLength.baseUnit == NSUnitLength.meters);
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:sum requiringSecureCoding:YES error:NULL];
    IS([NSKeyedUnarchiver unarchivedObjectOfClass:[NSMeasurement class] fromData:data error:NULL], sum);
    NSUnitLength *step = [[NSUnitLength alloc] initWithSymbol:@"step"
                                                    converter:[[NSUnitConverterLinear alloc] initWithCoefficient:0.75]];
    CHECK([of(4, step) measurementByConvertingToUnit:NSUnitLength.meters].doubleValue == 3);
}

static NSString *measured(NSString *locale, NSMeasurementFormatterUnitOptions options, NSFormattingUnitStyle style,
                          NSMeasurement *measurement) {
    NSMeasurementFormatter *formatter = [NSMeasurementFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:locale];
    formatter.unitOptions = options;
    formatter.unitStyle = style;
    return [formatter stringFromMeasurement:measurement];
}
static void measurements(void) {
    NSMeasurement *way = of(5.5, NSUnitLength.kilometers), *warm = of(20, NSUnitTemperature.celsius);
    NSMeasurementFormatterUnitOptions given = NSMeasurementFormatterUnitOptionsProvidedUnit;
    IS(measured(@"en_US", 0, NSFormattingUnitStyleMedium, way), @"3.418 mi");
    IS(measured(@"en_US", given, NSFormattingUnitStyleMedium, way), @"5.5 km");
    IS(measured(@"en_US", given, NSFormattingUnitStyleLong, of(1, NSUnitLength.kilometers)), @"1 kilometer");
    IS(measured(@"en_US", 0, NSFormattingUnitStyleMedium, warm), @"68°F");
    IS(measured(@"en_US", given, NSFormattingUnitStyleMedium, of(-5, NSUnitTemperature.celsius)), @"-5°C");
    IS(measured(@"ko_KR", 0, NSFormattingUnitStyleMedium, way), @"5.5km");
    IS(measured(@"ko_KR", 0, NSFormattingUnitStyleLong, way), @"5.5킬로미터");
    IS(measured(@"de_DE", 0, NSFormattingUnitStyleLong, way), @"5,5 Kilometer");
    IS(measured(@"ko_KR", NSMeasurementFormatterUnitOptionsNaturalScale, NSFormattingUnitStyleMedium,
                of(1500, NSUnitLength.meters)),
       @"1.5km");
    IS(measured(@"ko_KR", NSMeasurementFormatterUnitOptionsNaturalScale, NSFormattingUnitStyleMedium,
                of(0.25, NSUnitLength.meters)),
       @"25cm");
    IS(measured(@"en_US", given, NSFormattingUnitStyleMedium, of(3, [[NSUnit alloc] initWithSymbol:@"eggs"])),
       @"3 eggs");
    NSMeasurementFormatter *formatter = [NSMeasurementFormatter new];
    IS([formatter stringFromUnit:NSUnitVolume.liters], @"L");
    formatter.numberFormatter.maximumFractionDigits = 0;
    NSNumberFormatter *numbers = [formatter.numberFormatter copy];
    numbers.maximumFractionDigits = 0;
    formatter.numberFormatter = numbers;
    formatter.unitOptions = given;
    IS([formatter stringFromMeasurement:of(2.4, NSUnitSpeed.kilometersPerHour)], @"2 km/h");

    NSLengthFormatter *lengths = [NSLengthFormatter new];
    IS([lengths stringFromValue:3 unit:NSLengthFormatterUnitFoot], @"3 ft");
    IS([lengths stringFromMeters:3218.688], @"2 mi");
    NSLengthFormatterUnit used;
    IS([lengths unitStringFromMeters:0.3048 usedUnit:&used], @"ft");
    CHECK(used == NSLengthFormatterUnitFoot);
    NSMassFormatter *masses = [NSMassFormatter new];
    masses.unitStyle = NSFormattingUnitStyleLong;
    IS([masses stringFromValue:1.5 unit:NSMassFormatterUnitKilogram], @"1.5 kilograms");
    IS([[NSEnergyFormatter new] stringFromJoules:2500], @"2.5 kJ");
}

static void sizes(void) {
#define SIZE(count, style) \
    [NSByteCountFormatter stringFromByteCount:count countStyle:NSByteCountFormatterCountStyle##style]
    IS(SIZE(0, File), @"Zero KB");
    IS(SIZE(1, File), @"1 byte");
    IS(SIZE(999, File), @"999 bytes");
    IS(SIZE(1500, File), @"2 KB");
    IS(SIZE(1234567, File), @"1.2 MB");
    IS(SIZE(1234567890, File), @"1.23 GB");
    IS(SIZE(1073741824, Memory), @"1 GB");
    IS(SIZE(1000, Memory), @"1,000 bytes");
    IS(SIZE(LLONG_MAX, File), @"9.22 EB");
    IS(SIZE(-2000, File), @"-2 KB");
    NSByteCountFormatter *formatter = [NSByteCountFormatter new];
    formatter.allowedUnits = NSByteCountFormatterUseMB;
    IS([formatter stringFromByteCount:1500000000], @"1,500 MB");
    formatter.includesUnit = NO;
    IS([formatter stringFromByteCount:2500000], @"2.5");
    formatter = [NSByteCountFormatter new];
    formatter.includesActualByteCount = YES;
    formatter.allowsNonnumericFormatting = NO;
    IS([formatter stringFromByteCount:1234567], @"1.2 MB (1,234,567 bytes)");
    IS([formatter stringFromByteCount:0], @"0 bytes");
    IS([NSByteCountFormatter stringFromMeasurement:of(2, NSUnitInformationStorage.gigabytes) countStyle:0], @"2 GB");
}

static NSString *lasts(NSTimeInterval seconds, NSDateComponentsFormatterUnitsStyle style, NSCalendarUnit units,
                       NSDateComponentsFormatterZeroFormattingBehavior zeros) {
    NSDateComponentsFormatter *formatter = [NSDateComponentsFormatter new];
    formatter.unitsStyle = style;
    formatter.allowedUnits = units;
    formatter.zeroFormattingBehavior = zeros;
    return [formatter stringFromTimeInterval:seconds];
}
static void times(void) {
    NSCalendarUnit clock = NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitSecond;
    NSDateComponentsFormatterZeroFormattingBehavior plain = NSDateComponentsFormatterZeroFormattingBehaviorDefault,
                                                    pad = NSDateComponentsFormatterZeroFormattingBehaviorPad;
    IS(lasts(3661, NSDateComponentsFormatterUnitsStylePositional, clock, plain), @"1:01:01");
    IS(lasts(65, NSDateComponentsFormatterUnitsStylePositional, clock, plain), @"1:05");
    IS(lasts(65, NSDateComponentsFormatterUnitsStylePositional, clock, pad), @"00:01:05");
    IS(lasts(5, NSDateComponentsFormatterUnitsStylePositional, NSCalendarUnitMinute | NSCalendarUnitSecond, 0),
       @"0:05");
    IS(lasts(3605, NSDateComponentsFormatterUnitsStyleAbbreviated, clock, plain), @"1h 5s");
    IS(lasts(3605, NSDateComponentsFormatterUnitsStyleAbbreviated, clock, 0), @"1h 0m 5s");
    IS(lasts(3605, NSDateComponentsFormatterUnitsStyleShort, clock, plain), @"1 hr, 5 sec");
    IS(lasts(7260, NSDateComponentsFormatterUnitsStyleFull, clock, plain), @"2 hours, 1 minute");
    IS(lasts(65, NSDateComponentsFormatterUnitsStyleSpellOut, clock, plain), @"one minute, five seconds");
    IS(lasts(65, NSDateComponentsFormatterUnitsStyleBrief, clock, plain), @"1min 5sec");
    IS(lasts(0, NSDateComponentsFormatterUnitsStyleFull, clock, plain), @"0 seconds");
    IS(lasts(-65, NSDateComponentsFormatterUnitsStylePositional, clock, plain), @"-1:05");
    IS(lasts(90000, NSDateComponentsFormatterUnitsStyleFull, 0, plain), @"1 day, 1 hour");
    NSDateComponentsFormatter *formatter = [NSDateComponentsFormatter new];
    formatter.unitsStyle = NSDateComponentsFormatterUnitsStyleFull;
    formatter.maximumUnitCount = 1;
    IS([formatter stringFromTimeInterval:3600 + 45 * 60], @"2 hours");
    formatter.includesTimeRemainingPhrase = formatter.includesApproximationPhrase = YES;
    IS([formatter stringFromTimeInterval:120], @"About 2 minutes remaining");
    formatter = [NSDateComponentsFormatter new];
    formatter.collapsesLargestUnit = YES;
    formatter.allowedUnits = clock;
    formatter.unitsStyle = NSDateComponentsFormatterUnitsStyleAbbreviated;
    IS([formatter stringFromTimeInterval:75], @"75s");
    NSCalendar *korean = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    korean.locale = [NSLocale localeWithLocaleIdentifier:@"ko_KR"];
    formatter.calendar = korean;
    formatter.unitsStyle = NSDateComponentsFormatterUnitsStyleFull;
    IS([formatter stringFromTimeInterval:3 * 3600 + 5 * 60], @"3시간 5분");
    NSDateComponents *components = [NSDateComponents new];
    components.hour = 2;
    components.minute = 30;
    IS([NSDateComponentsFormatter localizedStringFromDateComponents:components
                                                         unitsStyle:NSDateComponentsFormatterUnitsStyleShort],
       @"2 hr, 30 min");
    THROWS(formatter.allowedUnits = NSCalendarUnitWeekday);
}

static void people(void) {
    NSPersonNameComponentsFormatter *formatter = [NSPersonNameComponentsFormatter new];
    NSPersonNameComponents *name = [formatter personNameComponentsFromString:@"Dr. Charles Robert Darwin Jr."];
    IS(name.namePrefix, @"Dr.");
    IS(name.givenName, @"Charles");
    IS(name.middleName, @"Robert");
    IS(name.familyName, @"Darwin");
    IS(name.nameSuffix, @"Jr.");
    NSString *wanted[] = {@"Charles Darwin", @"Charles", @"Charles Darwin", @"Dr. Charles Robert Darwin Jr.", @"CD"};
    for (NSPersonNameComponentsFormatterStyle style = 0; style < 5; style++) {
        formatter.style = style;
        IS([formatter stringFromPersonNameComponents:name], wanted[style]);
    }
    name.nickname = @"Charlie";
    IS([NSPersonNameComponentsFormatter
           localizedStringFromPersonNameComponents:name
                                             style:NSPersonNameComponentsFormatterStyleShort
                                           options:0],
       @"Charlie");
    formatter.style = 0;
    // The letters of a name say which part comes first.
    NSPersonNameComponents *korean = [formatter personNameComponentsFromString:@"홍길동"];
    IS(korean.familyName, @"홍");
    IS(korean.givenName, @"길동");
    IS([formatter stringFromPersonNameComponents:korean], @"홍길동");
    IS([formatter personNameComponentsFromString:@"남궁민수"].familyName, @"남궁");
    IS([formatter stringFromPersonNameComponents:[formatter personNameComponentsFromString:@"王小明"]], @"王小明");
    NSPersonNameComponents *painter = [formatter personNameComponentsFromString:@"van Gogh, Vincent Willem"];
    IS(painter.familyName, @"van Gogh");
    IS(painter.givenName, @"Vincent");
    IS([formatter personNameComponentsFromString:@"Ludwig van Beethoven"].familyName, @"van Beethoven");
    NSPersonNameComponents *plato = [formatter personNameComponentsFromString:@"Plato"];
    CHECK([plato.givenName isEqual:@"Plato"] && !plato.familyName && ![formatter personNameComponentsFromString:@" "]);
    NSAttributedString *text = [formatter annotatedStringFromPersonNameComponents:painter];
    IS([text attributesAtIndex:0 effectiveRange:NULL][NSPersonNameComponentKey], NSPersonNameComponentGivenName);
    NSData *data = [NSKeyedArchiver archivedDataWithRootObject:name requiringSecureCoding:YES error:NULL];
    IS([NSKeyedUnarchiver unarchivedObjectOfClass:[NSPersonNameComponents class] fromData:data error:NULL], name);
}

int bench_main(void) {
    @autoreleasepool {
        // The region of the user, which is read once.
        [NSUserDefaults.standardUserDefaults setObject:@"en_US" forKey:@"AppleLocale"];
        [NSUserDefaults.standardUserDefaults setObject:@{@"gregorian" : @3} forKey:@"AppleFirstWeekday"];
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"AppleICUForce24HourTime"];
        IS(NSLocale.currentLocale.localeIdentifier, @"en_US");
        CHECK([NSCalendar currentCalendar].firstWeekday == 3);
        NSDateFormatter *evening = [NSDateFormatter new];
        evening.timeStyle = NSDateFormatterShortStyle;
        evening.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        IS([evening stringFromDate:[NSDate dateWithTimeIntervalSince1970:20 * 3600]], @"20:00");
        units();
        measurements();
        sizes();
        times();
        people();
    }
    return 0;
}
