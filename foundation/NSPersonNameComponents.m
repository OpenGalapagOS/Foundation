// SPDX-License-Identifier: Apache-2.0
// The parts of the names of people, put together and taken apart as their languages do it.
#import "coder.h"

NSString *const NSPersonNameComponentKey = @"NSPersonNameComponentKey";
NSString *const NSPersonNameComponentGivenName = @"givenName";
NSString *const NSPersonNameComponentFamilyName = @"familyName";
NSString *const NSPersonNameComponentMiddleName = @"middleName";
NSString *const NSPersonNameComponentPrefix = @"namePrefix";
NSString *const NSPersonNameComponentSuffix = @"nameSuffix";
NSString *const NSPersonNameComponentNickname = @"nickname";
NSString *const NSPersonNameComponentDelimiter = @"delimiter";

@implementation NSPersonNameComponents
@synthesize namePrefix = _namePrefix, givenName = _givenName, middleName = _middleName, familyName = _familyName,
            nameSuffix = _nameSuffix, nickname = _nickname, phoneticRepresentation = _phoneticRepresentation;
static NSArray *names(void) {
    return @[ @"namePrefix", @"givenName", @"middleName", @"familyName", @"nameSuffix", @"nickname" ];
}
- (void)dealloc {
    [_namePrefix release];
    [_givenName release];
    [_middleName release];
    [_familyName release];
    [_nameSuffix release];
    [_nickname release];
    [_phoneticRepresentation release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    NSPersonNameComponents *copy = [[[self class] alloc] init];
    for (NSString *one in names()) [copy setValue:[self valueForKey:one] forKey:one];
    [copy setPhoneticRepresentation:_phoneticRepresentation];
    return copy;
}
- (NSUInteger)hash {
    return [_givenName hash] ^ [_familyName hash];
}
- (BOOL)isEqual:(id)object {
    if (object == self) return YES;
    if (![object isKindOfClass:[NSPersonNameComponents class]]) return NO;
    for (NSString *one in names()) {
        NSString *mine = [self valueForKey:one], *its = [object valueForKey:one];
        if (mine != its && ![mine isEqual:its]) return NO;
    }
    NSPersonNameComponents *its = [object phoneticRepresentation];
    return _phoneticRepresentation == its || [_phoneticRepresentation isEqual:its];
}
- (NSString *)description {
    NSMutableArray *parts = [NSMutableArray array];
    for (NSString *one in names())
        if ([self valueForKey:one])
            [parts addObject:[NSString stringWithFormat:@"%@ = %@", one, [self valueForKey:one]]];
    return [NSString stringWithFormat:@"<%@: %p> {%@}", [self class], self, [parts componentsJoinedByString:@", "]];
}
+ (BOOL)supportsSecureCoding {
    return YES;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    for (NSString *one in names())
        [coder encodeObject:[self valueForKey:one] forKey:[@"NS." stringByAppendingString:one]];
    [coder encodeObject:_phoneticRepresentation forKey:@"NS.nameComponentsPrivate"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super init])) return nil;
    for (NSString *one in names())
        [self setValue:[coder decodeObjectOfClass:[NSString class] forKey:[@"NS." stringByAppendingString:one]]
                forKey:one];
    [self setPhoneticRepresentation:[coder decodeObjectOfClass:[NSPersonNameComponents class]
                                                        forKey:@"NS.nameComponentsPrivate"]];
    return self;
}
@end

@implementation NSPersonNameComponentsFormatter
@synthesize style = _style, phonetic = _isPhonetic;
- (void)dealloc {
    [_locale release];
    [super dealloc];
}
- (id)copyWithZone:(NSZone *)zone {
    NSPersonNameComponentsFormatter *copy = [super copyWithZone:zone];
    copy->_style = _style;
    copy->_isPhonetic = _isPhonetic;
    copy->_locale = [_locale copy];
    return copy;
}
- (NSLocale *)locale {
    return _locale ? _locale : [NSLocale currentLocale];
}
- (void)setLocale:(NSLocale *)locale {
    [_locale autorelease];
    _locale = [locale copy];
}
+ (NSString *)localizedStringFromPersonNameComponents:(NSPersonNameComponents *)components
                                                style:(NSPersonNameComponentsFormatterStyle)style
                                              options:(NSPersonNameComponentsFormatterOptions)options {
    NSPersonNameComponentsFormatter *formatter = [[[self alloc] init] autorelease];
    [formatter setStyle:style];
    [formatter setPhonetic:(options & NSPersonNameComponentsFormatterPhonetic) != 0];
    return [formatter stringFromPersonNameComponents:components];
}

// What a name is written with. The letters say more of a name than the language of the reader does.
enum script { NOTHING, HAN, KANA, HANGUL, OTHER };
static enum script script_of(NSString *text) {
    enum script found = NOTHING;
    for (NSUInteger at = 0; at < [text length]; at++) {
        unichar one = [text characterAtIndex:at];
        if ((one >= 0xac00 && one <= 0xd7a3) || (one >= 0x1100 && one <= 0x11ff) || (one >= 0x3130 && one <= 0x318f))
            return HANGUL;
        if (one >= 0x3040 && one <= 0x30ff)
            found = KANA;
        else if ((one >= 0x3400 && one <= 0x9fff) || (one >= 0xf900 && one <= 0xfaff) ||
                 (one >= 0xd800 && one <= 0xdbff))
            found = found == KANA ? KANA : HAN;
        else if (found == NOTHING && [[NSCharacterSet letterCharacterSet] characterIsMember:one])
            found = OTHER;
    }
    return found;
}
// The languages of Latin letters that say the family first.
static BOOL is_family_first(NSLocale *locale) { return [@[ @"hu", @"vi" ] containsObject:[locale languageCode]]; }
static void add(NSMutableArray *parts, NSString *name, NSString *value) {
    if ([value length]) [parts addObject:@[ name, value ]];
}
static NSString *initial(NSString *name) {
    if (![name length]) return @"";
    return [name substringWithRange:[name rangeOfComposedCharacterSequenceAtIndex:0]];
}
// The parts in their order, each with its name, and what is between them.
- (NSArray *)_partsOf:(NSPersonNameComponents *)components separator:(NSString **)separator {
    if (_isPhonetic) {
        components = [components phoneticRepresentation];
        if (!components) return @[];
    }
    NSString *given = [components givenName], *family = [components familyName];
    enum script script = script_of([NSString stringWithFormat:@"%@%@", family ? family : @"", given ? given : @""]);
    BOOL is_east = script == HAN || script == KANA || script == HANGUL;
    BOOL family_first = is_east || (script == OTHER && is_family_first([self locale]));
    // Japanese names in both kinds of letters keep a space, those in Chinese letters or Hangul have none.
    *separator = is_east && script != KANA ? @"" : @" ";
    NSMutableArray *parts = [NSMutableArray array];
    if (_style == NSPersonNameComponentsFormatterStyleAbbreviated) {
        *separator = @"";
        if (script == HANGUL || script == HAN || script == KANA) {
            // One syllable says nothing of a name in Hangul, whose given name is what people go by.
            if (script == HANGUL)
                add(parts, NSPersonNameComponentGivenName, [given length] ? given : family);
            else
                add(parts, NSPersonNameComponentFamilyName, [family length] ? family : given);
            return parts;
        }
        NSArray *both = @[
            @[ NSPersonNameComponentGivenName, initial(given) ], @[ NSPersonNameComponentFamilyName, initial(family) ]
        ];
        if (family_first) both = [[both reverseObjectEnumerator] allObjects];
        for (NSArray *one in both) add(parts, one[0], [one[1] uppercaseString]);
        return parts;
    }
    if (_style == NSPersonNameComponentsFormatterStyleShort) {
        if (is_east && ![[components nickname] length]) {
            // Nobody goes by a part of such a name.
            add(parts, NSPersonNameComponentFamilyName, family);
            add(parts, NSPersonNameComponentGivenName, given);
            return parts;
        }
        if ([[components nickname] length])
            add(parts, NSPersonNameComponentNickname, [components nickname]);
        else
            add(parts, [given length] ? NSPersonNameComponentGivenName : NSPersonNameComponentFamilyName,
                [given length] ? given : family);
        return parts;
    }
    BOOL is_long = _style == NSPersonNameComponentsFormatterStyleLong;
    if (is_long && !is_east) add(parts, NSPersonNameComponentPrefix, [components namePrefix]);
    if (family_first) add(parts, NSPersonNameComponentFamilyName, family);
    add(parts, NSPersonNameComponentGivenName, given);
    if (is_long) add(parts, NSPersonNameComponentMiddleName, [components middleName]);
    if (!family_first) add(parts, NSPersonNameComponentFamilyName, family);
    if (is_long && is_east) add(parts, NSPersonNameComponentPrefix, [components namePrefix]);
    if (is_long) add(parts, NSPersonNameComponentSuffix, [components nameSuffix]);
    return parts;
}
- (NSString *)stringFromPersonNameComponents:(NSPersonNameComponents *)components {
    return [[self annotatedStringFromPersonNameComponents:components] string];
}
- (NSAttributedString *)annotatedStringFromPersonNameComponents:(NSPersonNameComponents *)components {
    CHECK(components, "there are no components");
    NSString *separator = @" ";
    NSMutableAttributedString *text = [[[NSMutableAttributedString alloc] init] autorelease];
    for (NSArray *one in [self _partsOf:components separator:&separator]) {
        if ([text length] && [separator length])
            [text
                appendAttributedString:[[[NSAttributedString alloc]
                                           initWithString:separator
                                               attributes:@{NSPersonNameComponentKey : NSPersonNameComponentDelimiter}]
                                           autorelease]];
        [text appendAttributedString:[[[NSAttributedString alloc] initWithString:one[1]
                                                                      attributes:@{NSPersonNameComponentKey : one[0]}]
                                         autorelease]];
    }
    return text;
}
- (NSString *)stringForObjectValue:(id)object {
    return [object isKindOfClass:[NSPersonNameComponents class]] ? [self stringFromPersonNameComponents:object] : nil;
}

#pragma mark Out of text

- (NSPersonNameComponents *)personNameComponentsFromString:(NSString *)string {
    NSCharacterSet *blanks = [NSCharacterSet whitespaceAndNewlineCharacterSet];
    NSMutableArray *words = [NSMutableArray array];
    NSRange comma = [string rangeOfString:@","];
    for (NSString *one in [string componentsSeparatedByCharactersInSet:blanks])
        if ([one length]) [words addObject:one];
    if (![words count]) return nil;
    NSPersonNameComponents *made = [[[NSPersonNameComponents alloc] init] autorelease];
    enum script script = script_of(string);
    if (script == HAN || script == KANA || script == HANGUL) {
        if ([words count] > 1) {
            [made setFamilyName:words[0]];
            [made setGivenName:[[words subarrayWithRange:NSMakeRange(1, [words count] - 1)]
                                   componentsJoinedByString:@" "]];
            return made;
        }
        NSString *whole = words[0];
        NSUInteger length = [whole length];
        // One syllable or letter is the family, but for the few families that have two.
        static NSString *const two =
            @"남궁 황보 제갈 사공 선우 서문 독고 동방 歐陽 欧阳 司馬 司马 諸葛 诸葛 上官 皇甫 令狐";
        BOOL has_two = length > 2 && [[two componentsSeparatedByString:@" "] containsObject:[whole substringToIndex:2]];
        // Where a Japanese name is cut can not be told from its letters.
        if (length < 2 || script == KANA) {
            [made setGivenName:whole];
            return made;
        }
        [made setFamilyName:[whole substringToIndex:has_two ? 2 : 1]];
        [made setGivenName:[whole substringFromIndex:has_two ? 2 : 1]];
        return made;
    }

    NSArray *prefixes =
        @[ @"mr", @"mrs", @"ms", @"miss", @"dr", @"prof", @"sir", @"rev", @"herr", @"frau", @"m", @"mme" ];
    NSArray *suffixes = @[ @"jr", @"sr", @"ii", @"iii", @"iv", @"phd", @"md", @"esq" ];
    NSArray *joins = @[ @"van", @"von", @"de", @"der", @"den", @"da", @"di", @"del", @"la", @"le", @"bin", @"al" ];
    NSString * (^plain)(NSString *) =
        ^(NSString *word) { return [[word lowercaseString] stringByReplacingOccurrencesOfString:@"." withString:@""]; };
    NSString * (^clean)(NSString *) = ^(NSString *word) {
        return [word stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@","]];
    };
    if ([words count] > 1 && ([prefixes containsObject:plain(words[0])] && ([words[0] length] > 1))) {
        [made setNamePrefix:words[0]];
        [words removeObjectAtIndex:0];
    }
    if ([words count] > 1 && [suffixes containsObject:plain(clean([words lastObject]))]) {
        [made setNameSuffix:clean([words lastObject])];
        [words removeLastObject];
        // Only the comma before it.
        if ([[words lastObject] hasSuffix:@","]) {
            [words replaceObjectAtIndex:[words count] - 1 withObject:clean([words lastObject])];
            comma = NSMakeRange(NSNotFound, 0);
        }
    }
    if (comma.location != NSNotFound) {
        // The family, and then the rest.
        NSMutableArray *family = [NSMutableArray array];
        while ([words count] > 1) {
            NSString *one = words[0];
            [family addObject:clean(one)];
            [words removeObjectAtIndex:0];
            if ([one hasSuffix:@","]) break;
        }
        [made setFamilyName:[family componentsJoinedByString:@" "]];
        [made setGivenName:clean(words[0])];
        if ([words count] > 1)
            [made setMiddleName:[[words subarrayWithRange:NSMakeRange(1, [words count] - 1)]
                                    componentsJoinedByString:@" "]];
        return made;
    }
    if (is_family_first([self locale]) && [words count] > 1) {
        [made setFamilyName:words[0]];
        [words removeObjectAtIndex:0];
        [made setGivenName:words[0]];
        [words removeObjectAtIndex:0];
    } else {
        [made setGivenName:words[0]];
        [words removeObjectAtIndex:0];
        if (![words count]) return made;
        NSUInteger from = [words count] - 1;
        while (from > 0 && [joins containsObject:plain(words[from - 1])]) from--;
        [made setFamilyName:[[words subarrayWithRange:NSMakeRange(from, [words count] - from)]
                                componentsJoinedByString:@" "]];
        [words removeObjectsInRange:NSMakeRange(from, [words count] - from)];
    }
    if ([words count]) [made setMiddleName:[words componentsJoinedByString:@" "]];
    return made;
}
- (BOOL)getObjectValue:(id *)object forString:(NSString *)string errorDescription:(NSString **)error {
    NSPersonNameComponents *made = [self personNameComponentsFromString:string];
    if (!made && error) *error = @"There is no name in the text.";
    if (made && object) *object = made;
    return made != nil;
}
- (void)encodeWithCoder:(NSCoder *)coder {
    [super encodeWithCoder:coder];
    [coder encodeInteger:(NSInteger)_style forKey:@"NS.style"];
    [coder encodeBool:_isPhonetic forKey:@"NS.phonetic"];
    [coder encodeObject:_locale forKey:@"NS.locale"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
    if (!(self = [super initWithCoder:coder])) return nil;
    _style = (NSPersonNameComponentsFormatterStyle)[coder decodeIntegerForKey:@"NS.style"];
    _isPhonetic = [coder decodeBoolForKey:@"NS.phonetic"];
    _locale = [[coder decodeObjectOfClass:[NSLocale class] forKey:@"NS.locale"] copy];
    return self;
}
@end
