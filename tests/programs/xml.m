// SPDX-License-Identifier: Apache-2.0
// XML as it is told to a delegate, and libxml2 and libz as a program calls them.
#import <Foundation/Foundation.h>
#include <bench.h>
#include <libxml/parser.h>
#include <libxml/xpath.h>
#include <zlib.h>

#define IS(one, other) \
    do { \
        id its_ = (one), expected_ = (other); \
        if (![its_ isEqual:expected_]) NSLog(@"line %d: %@ and not %@", __LINE__, its_, expected_); \
        CHECK([its_ isEqual:expected_]); \
    } while (0)

// Writes down what it is told, as a line.
@interface Listener : NSObject <NSXMLParserDelegate>
@property NSMutableString *told;
@property NSData *outside;
@property NSString *stopsAt;
@property NSInteger line;
@end
@implementation Listener
- (instancetype)init {
    if ((self = [super init])) _told = [NSMutableString string];
    return self;
}
- (void)parserDidStartDocument:(NSXMLParser *)parser {
    [_told appendString:@"["];
}
- (void)parserDidEndDocument:(NSXMLParser *)parser {
    [_told appendString:@"]"];
}
- (void)parser:(NSXMLParser *)parser
    didStartElement:(NSString *)name
       namespaceURI:(NSString *)uri
      qualifiedName:(NSString *)qualified
         attributes:(NSDictionary<NSString *, NSString *> *)attributes {
    [_told appendFormat:@"<%@", name];
    if (uri) [_told appendFormat:@"{%@}%@", uri, qualified];
    for (NSString *key in [attributes.allKeys sortedArrayUsingSelector:@selector(compare:)])
        [_told appendFormat:@" %@=%@", key, attributes[key]];
    [_told appendString:@">"];
    if ([name isEqual:_stopsAt]) {
        _line = parser.lineNumber;
        [parser abortParsing];
    }
}
- (void)parser:(NSXMLParser *)parser
    didEndElement:(NSString *)name
     namespaceURI:(NSString *)uri
    qualifiedName:(NSString *)qualified {
    [_told appendFormat:@"</%@>", name];
}
- (void)parser:(NSXMLParser *)parser didStartMappingPrefix:(NSString *)prefix toURI:(NSString *)uri {
    [_told appendFormat:@"+%@:%@", prefix, uri];
}
- (void)parser:(NSXMLParser *)parser didEndMappingPrefix:(NSString *)prefix {
    [_told appendFormat:@"-%@", prefix];
}
- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)characters {
    [_told appendString:characters];
}
- (void)parser:(NSXMLParser *)parser foundComment:(NSString *)comment {
    [_told appendFormat:@"(%@)", comment];
}
- (void)parser:(NSXMLParser *)parser foundCDATA:(NSData *)data {
    [_told appendFormat:@"'%@'", [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]];
}
- (void)parser:(NSXMLParser *)parser foundProcessingInstructionWithTarget:(NSString *)target data:(NSString *)data {
    [_told appendFormat:@"?%@ %@?", target, data];
}
- (NSData *)parser:(NSXMLParser *)parser resolveExternalEntityName:(NSString *)name systemID:(NSString *)systemID {
    [_told appendFormat:@"&%@ %@;", name, systemID];
    return _outside;
}
- (void)parser:(NSXMLParser *)parser parseErrorOccurred:(NSError *)error {
    [_told appendFormat:@"!%ld", error.code];
}
@end

// What a document says of itself before it starts.
@interface Rules : Listener
@end
@implementation Rules
- (void)parser:(NSXMLParser *)parser foundElementDeclarationWithName:(NSString *)name model:(NSString *)model {
    [self.told appendFormat:@"%@ is %@\n", name, model];
}
- (void)parser:(NSXMLParser *)parser
    foundAttributeDeclarationWithName:(NSString *)name
                           forElement:(NSString *)element
                                 type:(NSString *)type
                         defaultValue:(NSString *)value {
    [self.told appendFormat:@"%@ of %@ is %@ or %@\n", name, element, type, value];
}
- (void)parser:(NSXMLParser *)parser foundInternalEntityDeclarationWithName:(NSString *)name value:(NSString *)value {
    [self.told appendFormat:@"%@ stands for %@\n", name, value];
}
- (void)parser:(NSXMLParser *)parser
    foundExternalEntityDeclarationWithName:(NSString *)name
                                  publicID:(NSString *)publicID
                                  systemID:(NSString *)systemID {
    [self.told appendFormat:@"%@ is at %@, %@\n", name, publicID, systemID];
}
- (void)parser:(NSXMLParser *)parser
    foundUnparsedEntityDeclarationWithName:(NSString *)name
                                  publicID:(NSString *)publicID
                                  systemID:(NSString *)systemID
                              notationName:(NSString *)notation {
    [self.told appendFormat:@"%@ is a %@ at %@\n", name, notation, systemID];
}
- (void)parser:(NSXMLParser *)parser
    foundNotationDeclarationWithName:(NSString *)name
                            publicID:(NSString *)publicID
                            systemID:(NSString *)systemID {
    [self.told appendFormat:@"%@ is told by %@\n", name, systemID];
}
- (void)parser:(NSXMLParser *)parser foundIgnorableWhitespace:(NSString *)space {
    [self.told appendString:@"_"];
}
@end

static NSString *told(NSString *document, void (^change)(NSXMLParser *parser, Listener *listener)) {
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:[document dataUsingEncoding:NSUTF8StringEncoding]];
    Listener *listener = [Listener new];
    parser.delegate = listener;
    if (change) change(parser, listener);
    BOOL good = [parser parse];
    CHECK(good == !parser.parserError && ![parser parse]);
    return listener.told;
}

static void documents(void) {
    IS(told(@"<?xml version='1.0'?><a b='1' c='&lt;2&#x20AC;'>x &amp; <b/><!--note--><![CDATA[<y>]]><?do it?></a>",
            nil),
       @"[<a b=1 c=<2€>x & <b></b>(note)'<y>'?do it?</a>]");
    IS(told(@"<섬>핀치</섬>", nil), @"[<섬>핀치</섬>]");
    NSString *spaces = @"<a xmlns='u:a' xmlns:p='u:p'><p:b p:c='1'/></a>";
    IS(told(spaces, nil), @"[<a xmlns=u:a xmlns:p=u:p><p:b p:c=1></p:b></a>]");
    IS(told(spaces, ^(NSXMLParser *parser, Listener *listener) { parser.shouldProcessNamespaces = YES; }),
       @"[<a{u:a}a><b{u:p}p:b p:c=1></b></a>]");
    IS(told(spaces,
            ^(NSXMLParser *parser, Listener *listener) {
                parser.shouldProcessNamespaces = parser.shouldReportNamespacePrefixes = YES;
            }),
       @"[+:u:a+p:u:p<a{u:a}a><b{u:p}p:b p:c=1></b></a>-p-]");
    // Bytes that say themselves how they are written.
    NSString *greek = @"<?xml version='1.0' encoding='ISO-8859-7'?><a>αβγ</a>";
    const unsigned char three[] = {0xe1, 0xe2, 0xe3};
    NSMutableData *data =
        [[greek componentsSeparatedByString:@"α"][0] dataUsingEncoding:NSASCIIStringEncoding].mutableCopy;
    [data appendBytes:three length:3];
    [data appendBytes:"</a>" length:4];
    for (NSData *one in @[ data, [@"<a>αβγ</a>" dataUsingEncoding:NSUTF16StringEncoding] ]) {
        NSXMLParser *parser = [[NSXMLParser alloc] initWithData:one];
        Listener *listener = [Listener new];
        parser.delegate = listener;
        CHECK([parser parse]);
        IS(listener.told, @"[<a>αβγ</a>]");
    }
    CHECK([[[NSXMLParser alloc] initWithData:data] parse]);
}

static void mistakes(void) {
    IS(told(@"<a><b></a>", nil), @"[<a><b>!76");
    IS(told(@"<a>&nothing;</a>", nil), @"[<a>&nothing (null);!26");
    IS(told(@"<a/><b/>", nil), @"[<a></a>!5");
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:[@"<a>\n<b></a>" dataUsingEncoding:NSUTF8StringEncoding]];
    CHECK(![parser parse] && parser.parserError.code == NSXMLParserTagNameMismatchError);
    IS(parser.parserError.domain, NSXMLParserErrorDomain);
    CHECK(parser.lineNumber == 2);
    CHECK(![[[NSXMLParser alloc] initWithData:[NSData data]] parse]);
    __block Listener *stopped;
    IS(told(@"<a>\n\n<b><c/></b></a>",
            ^(NSXMLParser *one, Listener *listener) {
                stopped = listener;
                listener.stopsAt = @"b";
            }),
       @"[<a>\n\n<b>!512");
    CHECK(stopped.line == 3);
    // Entities that would fill all memory.
    NSMutableString *bomb = [NSMutableString stringWithString:@"<!DOCTYPE a [<!ENTITY e0 'boom'>"];
    for (int i = 1; i < 12; i++) {
        [bomb appendFormat:@"<!ENTITY e%d '", i];
        for (int j = 0; j < 10; j++) [bomb appendFormat:@"&e%d;", i - 1];
        [bomb appendString:@"'>"];
    }
    [bomb appendString:@"]><a>&e11;</a>"];
    parser = [[NSXMLParser alloc] initWithData:[bomb dataUsingEncoding:NSUTF8StringEncoding]];
    CHECK(![parser parse] && parser.parserError.code == NSXMLParserEntityRefLoopError);
}

static void rules(void) {
    NSString *document = @"<!DOCTYPE a [<!ELEMENT a (b,(c|d)*,b?)><!ELEMENT b EMPTY><!ELEMENT c (#PCDATA|b)*>"
                          "<!ELEMENT d ANY><!ATTLIST a x (one|two) 'one' y CDATA #IMPLIED>"
                          "<!ENTITY me 'a <b/> finch'><!ENTITY far SYSTEM 'far.xml'><!NOTATION gif SYSTEM 'g'>"
                          "<!ENTITY picture SYSTEM 'p.gif' NDATA gif>]><a>\n<b/> <c>&me;, &me;</c></a>";
    NSXMLParser *parser = [[NSXMLParser alloc] initWithData:[document dataUsingEncoding:NSUTF8StringEncoding]];
    Rules *listener = [Rules new];
    parser.delegate = listener;
    CHECK([parser parse]);
    IS(listener.told, @"[a is (b,(c|d)*,b?)\nb is EMPTY\nc is (#PCDATA|b)*\nd is ANY\n"
                       "x of a is (one|two) or one\ny of a is CDATA or (null)\nme stands for a <b/> finch\n"
                       "far is at (null), far.xml\ngif is told by g\npicture is a gif at p.gif\n"
                       "<a x=one>_<b></b>_<c>a <b></b> finch, a <b></b> finch</c></a>]");
}

// A document with any byte of it changed is read or refused.
static void damaged(void) {
    NSMutableData *data = [@"<!DOCTYPE a [<!ELEMENT a (b,(c|d)*)><!ATTLIST a x (one|two) 'one'><!ENTITY me 'a<b/>'>]>"
                            "<a xmlns:p='u'>\n<p:b y='&me;'/><c>&me;&#65;</c><!--n--><![CDATA[x]]></a>"
                              dataUsingEncoding:NSUTF8StringEncoding]
                              .mutableCopy;
    for (NSUInteger at = 0; at < data.length; at++) {
        unsigned char *byte = (unsigned char *)data.mutableBytes + at, was = *byte;
        for (int change = 0; change < 3; change++) {
            *byte = (unsigned char[]){was ^ 1, '<', 0xff}[change];
            @autoreleasepool {
                NSXMLParser *parser = [[NSXMLParser alloc] initWithData:data];
                Rules *listener = [Rules new];
                parser.delegate = listener;
                CHECK([parser parse] == !parser.parserError);
            }
        }
        *byte = was;
    }
}

@interface Thrower : NSObject <NSXMLParserDelegate>
@end
@implementation Thrower
- (void)parser:(NSXMLParser *)parser foundComment:(NSString *)comment {
    [NSException raise:@"Enough" format:@"%@", comment];
}
@end
static void thrown(void) {
    NSXMLParser *parser =
        [[NSXMLParser alloc] initWithData:[@"<a><!--here--></a>" dataUsingEncoding:NSUTF8StringEncoding]];
    Thrower *thrower = [Thrower new];
    parser.delegate = thrower;
    NSString *said = nil;
    @try {
        [parser parse];
    } @catch (NSException *exception) { said = exception.reason; }
    IS(said, @"here");
}

// A file beside the document is read only where the program says so.
static void outside(void) {
    NSString *folder = [NSTemporaryDirectory() stringByAppendingPathComponent:@"xml"];
    [NSFileManager.defaultManager createDirectoryAtPath:folder
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:NULL];
    NSURL *part = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"part.xml"]];
    NSURL *whole = [NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"whole.xml"]];
    [@"secret" writeToURL:part atomically:NO encoding:NSUTF8StringEncoding error:NULL];
    [@"<!DOCTYPE a [<!ENTITY part SYSTEM 'part.xml'>]><a>&part;</a>" writeToURL:whole
                                                                     atomically:NO
                                                                       encoding:NSUTF8StringEncoding
                                                                          error:NULL];
    NSString * (^read)(void (^)(NSXMLParser *, Listener *)) = ^(void (^change)(NSXMLParser *, Listener *)) {
        NSXMLParser *parser = [[NSXMLParser alloc] initWithContentsOfURL:whole];
        Listener *listener = [Listener new];
        parser.delegate = listener;
        change(parser, listener);
        [parser parse];
        return (NSString *)listener.told;
    };
    IS(read(^(NSXMLParser *parser, Listener *listener){}), @"[<a>&part part.xml;</a>]");
    IS(read(^(NSXMLParser *parser, Listener *listener) {
           listener.outside = [@"other" dataUsingEncoding:NSUTF8StringEncoding];
       }),
       @"[<a>&part part.xml;other</a>]");
    for (NSNumber *policy in @[ @1, @2, @3 ]) {
        IS(read(^(NSXMLParser *parser, Listener *listener) {
               parser.externalEntityResolvingPolicy = policy.unsignedIntegerValue;
           }),
           @"[<a>secret</a>]");
    }
    IS(read(^(NSXMLParser *parser, Listener *listener) {
           parser.allowedExternalEntityURLs = [NSSet setWithObject:part];
       }),
       @"[<a>secret</a>]");
    IS(read(^(NSXMLParser *parser, Listener *listener) {
           parser.allowedExternalEntityURLs = [NSSet setWithObject:whole];
       }),
       @"[<a>&part part.xml;</a>]");
    NSXMLParser *none = [[NSXMLParser alloc]
        initWithContentsOfURL:[NSURL fileURLWithPath:[folder stringByAppendingPathComponent:@"none"]]];
    CHECK(![none parse] && [none.parserError.domain isEqual:NSCocoaErrorDomain]);
}

// The library as programs use it that are linked with it.
static void library(void) {
    static const char document[] = "<island><finch name='a'/><finch name='b'/></island>";
    xmlDocPtr read = xmlReadMemory(document, sizeof document - 1, NULL, NULL, 0);
    CHECK(read);
    xmlXPathContextPtr context = xmlXPathNewContext(read);
    xmlXPathObjectPtr found = xmlXPathEvalExpression(BAD_CAST "string(//finch[2]/@name)", context);
    CHECK(found && !strcmp((const char *)found->stringval, "b"));
    xmlXPathFreeObject(found);
    xmlXPathFreeContext(context);
    xmlChar *text = NULL;
    int size = 0;
    xmlDocDumpMemory(read, &text, &size);
    CHECK(text && strstr((const char *)text, "<finch name=\"b\"/>"));
    unsigned char small[200], again[200];
    uLongf length = sizeof small, whole = sizeof again;
    CHECK(compress2(small, &length, text, (uLong)size, 9) == Z_OK && length < (uLongf)size);
    CHECK(uncompress(again, &whole, small, length) == Z_OK && whole == (uLongf)size && !memcmp(again, text, whole));
    CHECK(crc32(0, (const Bytef *)"123456789", 9) == 0xcbf43926 && !strcmp(zlibVersion(), ZLIB_VERSION));
    small[length / 2] ^= 0x10;
    CHECK(uncompress(again, &whole, small, length) == Z_DATA_ERROR);
    xmlFree(text);
    xmlFreeDoc(read);
}

int bench_main(void) {
    @autoreleasepool {
        documents();
        mistakes();
        rules();
        damaged();
        thrown();
        outside();
        library();
    }
    return bench_wrong;
}
