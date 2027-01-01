// SPDX-License-Identifier: Apache-2.0
// XML told to a delegate as it is read. libxml2 reads it.
#import "common.h"
#include <libxml/SAX2.h>
#include <libxml/parser.h>
#include <libxml/parserInternals.h>
#include <libxml/uri.h>
#include <libxml/xmlerror.h>
#include <os/lock.h>

NSErrorDomain const NSXMLParserErrorDomain = @"NSXMLParserErrorDomain";

#define TELLS(message) [parser->_delegate respondsToSelector:@selector(message)]

@implementation NSXMLParser {
  @public
    id<NSXMLParserDelegate> _delegate;
    NSURL *_url;
    NSData *_data;
    NSInputStream *_stream;
    NSSet *_allowed;
    NSError *_error;
    NSMutableArray *_prefixes;
    xmlParserCtxtPtr _context;
    NSXMLParserExternalEntityResolvingPolicy _policy;
    BOOL _processesNamespaces, _reportsPrefixes, _resolvesEntities, _wasStarted, _wasAborted, _isWrong;
}

static NSString *text(const xmlChar *characters) {
    return characters ? [NSString stringWithUTF8String:(const char *)characters] : nil;
}

static NSString *named(const xmlChar *prefix, const xmlChar *name) {
    return prefix ? [NSString stringWithFormat:@"%s:%s", prefix, name] : text(name);
}

// While an entity is read, libxml2 has a context of its own for it. Both know the parser.
static NSXMLParser *parserOf(void *context) { return ((xmlParserCtxtPtr)context)->_private; }

static BOOL isLoud(xmlParserCtxtPtr context) { return !parserOf(context)->_wasAborted && !context->disableSAX; }

static void startDocument(void *context) {
    xmlSAX2StartDocument(context);
    NSXMLParser *parser = parserOf(context);
    if (TELLS(parserDidStartDocument:)) [parser->_delegate parserDidStartDocument:parser];
}

static void endDocument(void *context) {
    NSXMLParser *parser = parserOf(context);
    if (!parser->_isWrong && !parser->_wasAborted && TELLS(parserDidEndDocument:))
        [parser->_delegate parserDidEndDocument:parser];
}

static void startElement(void *context, const xmlChar *name, const xmlChar *prefix, const xmlChar *space, int spaces,
                         const xmlChar **mapped, int count, int defaulted, const xmlChar **values) {
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        NSMutableDictionary *attributes = [NSMutableDictionary dictionary];
        NSMutableArray *prefixes = [NSMutableArray array];
        for (int i = 0; i < spaces; i++) {
            NSString *own = text(mapped[2 * i]) ?: @"", *place = text(mapped[2 * i + 1]) ?: @"";
            if (!parser->_processesNamespaces)
                attributes[own.length ? [@"xmlns:" stringByAppendingString:own] : @"xmlns"] = place;
            if (!parser->_reportsPrefixes) continue;
            [prefixes addObject:own];
            if (TELLS(parser:didStartMappingPrefix:toURI:))
                [parser->_delegate parser:parser didStartMappingPrefix:own toURI:place];
        }
        if (parser->_reportsPrefixes) [parser->_prefixes addObject:prefixes];
        // Five for each: its name, prefix and namespace, and where its value starts and ends.
        for (const xmlChar **one = values; one < values + 5 * count; one += 5) {
            NSString *value = [[NSString alloc] initWithBytes:one[3]
                                                       length:(NSUInteger)(one[4] - one[3])
                                                     encoding:NSUTF8StringEncoding];
            attributes[named(one[1], one[0])] = value ?: @"";
            [value release];
        }
        if (!TELLS(parser:didStartElement:namespaceURI:qualifiedName:attributes:)) return;
        if (parser->_processesNamespaces) {
            [parser->_delegate parser:parser
                      didStartElement:text(name)
                         namespaceURI:text(space) ?: @""
                        qualifiedName:named(prefix, name)
                           attributes:attributes];
        } else {
            [parser->_delegate parser:parser
                      didStartElement:named(prefix, name)
                         namespaceURI:nil
                        qualifiedName:nil
                           attributes:attributes];
        }
    }
}

static void endElement(void *context, const xmlChar *name, const xmlChar *prefix, const xmlChar *space) {
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (TELLS(parser:didEndElement:namespaceURI:qualifiedName:)) {
            if (parser->_processesNamespaces) {
                [parser->_delegate parser:parser
                            didEndElement:text(name)
                             namespaceURI:text(space) ?: @""
                            qualifiedName:named(prefix, name)];
            } else {
                [parser->_delegate parser:parser didEndElement:named(prefix, name) namespaceURI:nil qualifiedName:nil];
            }
        }
        if (!parser->_prefixes.count) return;
        NSArray *prefixes = [[parser->_prefixes.lastObject retain] autorelease];
        [parser->_prefixes removeLastObject];
        for (NSString *one in prefixes.reverseObjectEnumerator) {
            if (TELLS(parser:didEndMappingPrefix:)) [parser->_delegate parser:parser didEndMappingPrefix:one];
        }
    }
}

static void foundCharacters(void *context, const xmlChar *characters, int length) {
    NSXMLParser *parser = parserOf(context);
    xmlParserCtxtPtr place = context;
    @autoreleasepool {
        NSString *found = [[[NSString alloc] initWithBytes:characters
                                                    length:(NSUInteger)length
                                                  encoding:NSUTF8StringEncoding] autorelease];
        // White space where the document's own rules let only elements stand.
        BOOL blank = place->myDoc && place->myDoc->intSubset && place->name;
        for (int i = 0; blank && i < length; i++) blank = strchr(" \t\r\n", characters[i]) && characters[i];
        if (blank && xmlIsMixedElement(place->myDoc, place->name) == 0) {
            if (TELLS(parser:foundIgnorableWhitespace:))
                [parser->_delegate parser:parser foundIgnorableWhitespace:found];
        } else if (found && TELLS(parser:foundCharacters:)) {
            [parser->_delegate parser:parser foundCharacters:found];
        }
    }
}

static void foundCDATA(void *context, const xmlChar *characters, int length) {
    NSXMLParser *parser = parserOf(context);
    if (!TELLS(parser:foundCDATA:)) return foundCharacters(context, characters, length);
    @autoreleasepool {
        [parser->_delegate parser:parser foundCDATA:[NSData dataWithBytes:characters length:(NSUInteger)length]];
    }
}

static void foundComment(void *context, const xmlChar *comment) {
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (TELLS(parser:foundComment:)) [parser->_delegate parser:parser foundComment:text(comment)];
    }
}

static void foundInstruction(void *context, const xmlChar *target, const xmlChar *data) {
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (TELLS(parser:foundProcessingInstructionWithTarget:data:))
            [parser->_delegate parser:parser foundProcessingInstructionWithTarget:text(target) data:text(data)];
    }
}

static void foundEntity(void *context, const xmlChar *name, int type, const xmlChar *publicID, const xmlChar *systemID,
                        xmlChar *content) {
    xmlSAX2EntityDecl(context, name, type, publicID, systemID, content);
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (type == XML_INTERNAL_GENERAL_ENTITY) {
            if (TELLS(parser:foundInternalEntityDeclarationWithName:value:))
                [parser->_delegate parser:parser foundInternalEntityDeclarationWithName:text(name) value:text(content)];
        } else if (type == XML_EXTERNAL_GENERAL_PARSED_ENTITY) {
            if (TELLS(parser:foundExternalEntityDeclarationWithName:publicID:systemID:))
                [parser->_delegate parser:parser
                    foundExternalEntityDeclarationWithName:text(name)
                                                  publicID:text(publicID)
                                                  systemID:text(systemID)];
        }
    }
}

static void foundUnparsedEntity(void *context, const xmlChar *name, const xmlChar *publicID, const xmlChar *systemID,
                                const xmlChar *notation) {
    xmlSAX2UnparsedEntityDecl(context, name, publicID, systemID, notation);
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (TELLS(parser:foundUnparsedEntityDeclarationWithName:publicID:systemID:notationName:))
            [parser->_delegate parser:parser
                foundUnparsedEntityDeclarationWithName:text(name)
                                              publicID:text(publicID)
                                              systemID:text(systemID)
                                          notationName:text(notation)];
    }
}

static void foundNotation(void *context, const xmlChar *name, const xmlChar *publicID, const xmlChar *systemID) {
    xmlSAX2NotationDecl(context, name, publicID, systemID);
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (TELLS(parser:foundNotationDeclarationWithName:publicID:systemID:))
            [parser->_delegate parser:parser
                foundNotationDeclarationWithName:text(name)
                                        publicID:text(publicID)
                                        systemID:text(systemID)];
    }
}

static void foundAttribute(void *context, const xmlChar *element, const xmlChar *name, int type, int how,
                           const xmlChar *value, xmlEnumerationPtr choices) {
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (TELLS(parser:foundAttributeDeclarationWithName:forElement:type:defaultValue:)) {
            static NSString *const types[] = {nil,         @"CDATA",   @"ID",       @"IDREF", @"IDREFS",  @"ENTITY",
                                              @"ENTITIES", @"NMTOKEN", @"NMTOKENS", @"",      @"NOTATION"};
            NSString *kind = type > 0 && type <= XML_ATTRIBUTE_NOTATION ? types[type] : nil;
            if (choices) {
                NSMutableArray *all = [NSMutableArray array];
                for (xmlEnumerationPtr one = choices; one; one = one->next) [all addObject:text(one->name)];
                kind = [NSString
                    stringWithFormat:@"%@%s(%@)", kind, kind.length ? " " : "", [all componentsJoinedByString:@"|"]];
            }
            [parser->_delegate parser:parser
                foundAttributeDeclarationWithName:text(name)
                                       forElement:text(element)
                                             type:kind
                                     defaultValue:text(value)];
        }
    }
    // It takes the choices for its own.
    xmlSAX2AttributeDecl(context, element, name, type, how, value, choices);
}

static NSString *modelOf(xmlElementContentPtr content, BOOL isWhole) {
    static const char *const often[] = {"", "", "?", "*", "+"};
    NSString *model = @"";
    if (!content) return model;
    switch (content->type) {
    case XML_ELEMENT_CONTENT_PCDATA: model = @"#PCDATA"; break;
    case XML_ELEMENT_CONTENT_ELEMENT: model = named(content->prefix, content->name); break;
    case XML_ELEMENT_CONTENT_SEQ:
    case XML_ELEMENT_CONTENT_OR: {
        NSMutableArray *all = [NSMutableArray array];
        xmlElementContentPtr rest = content;
        // A list is a chain of pairs. What is in parentheses says how often it stands.
        do {
            [all addObject:modelOf(rest->c1, NO)];
            rest = rest->c2;
        } while (rest && rest->type == content->type && rest->ocur == XML_ELEMENT_CONTENT_ONCE);
        if (rest) [all addObject:modelOf(rest, NO)];
        model = [all componentsJoinedByString:content->type == XML_ELEMENT_CONTENT_SEQ ? @"," : @"|"];
        isWhole = YES;
    }
    }
    return [NSString stringWithFormat:isWhole ? @"(%@)%s" : @"%@%s", model, often[content->ocur]];
}

static void foundElement(void *context, const xmlChar *name, int type, xmlElementContentPtr content) {
    xmlSAX2ElementDecl(context, name, type, content);
    NSXMLParser *parser = parserOf(context);
    @autoreleasepool {
        if (TELLS(parser:foundElementDeclarationWithName:model:))
            [parser->_delegate parser:parser
                foundElementDeclarationWithName:text(name)
                                          model:type == XML_ELEMENT_TYPE_EMPTY ? @"EMPTY"
                                                : type == XML_ELEMENT_TYPE_ANY ? @"ANY"
                                                                               : modelOf(content, YES)];
    }
}

// Whether the parser may read what an entity names.
static BOOL mayRead(NSXMLParser *parser, NSString *place) {
    NSURL *url = place ? [NSURL URLWithString:place] : nil;
    if (!url) return NO;
    if (!url.scheme) url = [NSURL fileURLWithPath:place];
    if ([parser->_allowed containsObject:url]) return YES;
    switch (parser->_policy) {
    case NSXMLParserResolveExternalEntitiesAlways: return YES;
    case NSXMLParserResolveExternalEntitiesNoNetwork: return url.isFileURL;
    case NSXMLParserResolveExternalEntitiesSameOriginOnly: {
        NSURL *own = parser->_url;
        NSNumber *port = url.port;
        return own && [url.scheme.lowercaseString isEqual:own.scheme.lowercaseString] &&
               [url.host ?: @"" caseInsensitiveCompare:own.host ?: @""] == NSOrderedSame &&
               (port == own.port || [port isEqual:own.port]);
    }
    default: return NO;
    }
}

// The parsers at work. A program that calls libxml2 itself has contexts too, and may keep there what it likes.
static CFMutableSetRef atWork;
static os_unfair_lock atWorkLock = OS_UNFAIR_LOCK_INIT;
static BOOL isAtWork(const void *parser) {
    os_unfair_lock_lock(&atWorkLock);
    BOOL answer = parser && CFSetContainsValue(atWork, parser);
    os_unfair_lock_unlock(&atWorkLock);
    return answer;
}

static xmlExternalEntityLoader nextLoader;
static xmlParserInputPtr load(const char *place, const char *publicID, xmlParserCtxtPtr context) {
    if (context && isAtWork(context->_private)) {
        @autoreleasepool {
            if (!mayRead(parserOf(context), text((const xmlChar *)place))) return NULL;
        }
    }
    return nextLoader(place, publicID, context);
}

static xmlEntityPtr entityOf(void *of, const xmlChar *name) {
    xmlParserCtxtPtr context = of;
    NSXMLParser *parser = parserOf(context);
    xmlEntityPtr entity = xmlSAX2GetEntity(context, name);
    BOOL isOutside = entity && entity->etype == XML_EXTERNAL_GENERAL_PARSED_ENTITY;
    if (entity && !isOutside) return entity;
    @autoreleasepool {
        if (isOutside && mayRead(parser, text(entity->URI))) return entity;
        // Inside the value of an attribute there are no characters to tell.
        if (isLoud(context) && context->instate != XML_PARSER_ATTRIBUTE_VALUE &&
            TELLS(parser:resolveExternalEntityName:systemID:)) {
            NSData *data = [parser->_delegate parser:parser
                           resolveExternalEntityName:text(name)
                                            systemID:isOutside ? text(entity->SystemID) : nil];
            if (data.length && data.length <= INT_MAX && !parser->_wasAborted)
                foundCharacters(context, data.bytes, (int)data.length);
        }
    }
    return entity;
}

static void happened(void *of, xmlErrorPtr what) {
    if (!what || !of || what->level <= XML_ERR_WARNING) return;
    xmlParserCtxtPtr context = of;
    NSXMLParser *parser = parserOf(context);
    // What follows the first error is no longer the document.
    if (!parser || parser->_wasAborted || parser->_isWrong) return;
    @autoreleasepool {
        NSMutableDictionary *more = [NSMutableDictionary dictionary];
        if (what->line > 0) more[@"NSXMLParserErrorLineNumber"] = @(what->line);
        if (what->int2 > 0) more[@"NSXMLParserErrorColumn"] = @(what->int2);
        NSString *message = [text((const xmlChar *)what->message)
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (message) more[@"NSXMLParserErrorMessage"] = message;
        NSError *error = [NSError errorWithDomain:NSXMLParserErrorDomain code:what->code userInfo:more];
        if (what->domain == XML_FROM_VALID) {
            if (TELLS(parser:validationErrorOccurred:)) [parser->_delegate parser:parser validationErrorOccurred:error];
            return;
        }
        if (!parser->_error) parser->_error = [error retain];
        parser->_isWrong = what->level == XML_ERR_FATAL;
        if (TELLS(parser:parseErrorOccurred:)) [parser->_delegate parser:parser parseErrorOccurred:error];
    }
}

- (instancetype)init {
    return [self initWithData:[NSData data]];
}
- (instancetype)initWithStream:(NSInputStream *)stream {
    if ((self = [self initWithData:[NSData data]])) _stream = [stream retain];
    return self;
}
- (instancetype)initWithData:(NSData *)data {
    if ((self = [super init])) {
        _data = [data copy];
        _prefixes = [NSMutableArray new];
    }
    return self;
}
- (instancetype)initWithContentsOfURL:(NSURL *)url {
    if (!url) {
        [self release];
        return nil;
    }
    if ((self = [self initWithData:[NSData data]])) _url = [url.absoluteURL retain];
    return self;
}
- (void)dealloc {
    [self _close];
    [_url release];
    [_data release];
    [_stream release];
    [_allowed release];
    [_error release];
    [_prefixes release];
    [super dealloc];
}
- (void)_close {
    if (!_context) return;
    if (_context->myDoc) xmlFreeDoc(_context->myDoc);
    _context->myDoc = NULL;
    xmlFreeParserCtxt(_context);
    _context = NULL;
}

- (BOOL)_open {
    static xmlSAXHandler handler;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        xmlInitParser();
        xmlSAXVersion(&handler, 2);
        handler.startDocument = startDocument;
        handler.endDocument = endDocument;
        handler.startElementNs = startElement;
        handler.endElementNs = endElement;
        handler.characters = handler.ignorableWhitespace = foundCharacters;
        handler.cdataBlock = foundCDATA;
        handler.comment = foundComment;
        handler.processingInstruction = foundInstruction;
        handler.entityDecl = foundEntity;
        handler.unparsedEntityDecl = foundUnparsedEntity;
        handler.notationDecl = foundNotation;
        handler.attributeDecl = foundAttribute;
        handler.elementDecl = foundElement;
        handler.getEntity = entityOf;
        handler.reference = NULL;
        handler.serror = happened;
        atWork = CFSetCreateMutable(NULL, 0, NULL);
        nextLoader = xmlGetExternalEntityLoader();
        xmlSetExternalEntityLoader(load);
    });
    _context = xmlCreatePushParserCtxt(&handler, NULL, NULL, 0, _url.absoluteString.UTF8String);
    if (!_context) return NO;
    _context->_private = self;
    xmlCtxtUseOptions(_context, XML_PARSE_NOENT | (_resolvesEntities ? XML_PARSE_DTDLOAD : 0));
    return YES;
}

- (BOOL)parse {
    if (_wasStarted) return NO;
    _wasStarted = YES;
    if (_url) {
        NSError *error = nil;
        NSData *data = [[NSData alloc] initWithContentsOfURL:_url options:NSDataReadingMappedIfSafe error:&error];
        if (!data) {
            _error = [error retain];
            return NO;
        }
        [_data release];
        _data = data;
    }
    if (![self _open]) {
        _error = [[NSError alloc] initWithDomain:NSXMLParserErrorDomain code:NSXMLParserOutOfMemoryError userInfo:nil];
        return NO;
    }
    // A delegate may let go of the parser.
    [self retain];
    os_unfair_lock_lock(&atWorkLock);
    CFSetAddValue(atWork, self);
    os_unfair_lock_unlock(&atWorkLock);
    @try {
        [self _read];
    } @finally {
        // A delegate may throw.
        os_unfair_lock_lock(&atWorkLock);
        CFSetRemoveValue(atWork, self);
        os_unfair_lock_unlock(&atWorkLock);
        [self autorelease];
    }
    return !_error;
}
- (void)_read {
    int answer = 0;
    // What a stream gives is read as it comes.
    if (_stream.streamStatus == NSStreamStatusNotOpen) [_stream open];
    while (_stream && !_wasAborted && !_isWrong) {
        uint8_t buffer[4096];
        NSInteger count = [_stream read:buffer maxLength:sizeof(buffer)];
        if (count < 0) {
            _error = [_stream.streamError retain];
            return;
        }
        if (!count) break;
        answer = xmlParseChunk(_context, (const char *)buffer, (int)count, 0);
    }
    const char *bytes = _data.bytes;
    for (NSUInteger rest = _data.length; rest && !_wasAborted && !_isWrong;) {
        int part = (int)MIN(rest, (NSUInteger)1 << 30);
        answer = xmlParseChunk(_context, bytes, part, 0);
        bytes += part;
        rest -= (NSUInteger)part;
    }
    if (!_wasAborted && !_isWrong) answer = xmlParseChunk(_context, NULL, 0, 1);
    if (answer && !_error) _error = [[NSError alloc] initWithDomain:NSXMLParserErrorDomain code:answer userInfo:nil];
}
- (void)abortParsing {
    if (!_context || _wasAborted) return;
    _wasAborted = YES;
    xmlStopParser(_context);
    [_error release];
    _error = [[NSError alloc] initWithDomain:NSXMLParserErrorDomain
                                        code:NSXMLParserDelegateAbortedParseError
                                    userInfo:nil];
    if ([_delegate respondsToSelector:@selector(parser:parseErrorOccurred:)])
        [_delegate parser:self parseErrorOccurred:_error];
}

- (id<NSXMLParserDelegate>)delegate {
    return _delegate;
}
- (void)setDelegate:(id<NSXMLParserDelegate>)delegate {
    _delegate = delegate;
}
- (BOOL)shouldProcessNamespaces {
    return _processesNamespaces;
}
- (void)setShouldProcessNamespaces:(BOOL)processes {
    _processesNamespaces = processes;
}
- (BOOL)shouldReportNamespacePrefixes {
    return _reportsPrefixes;
}
- (void)setShouldReportNamespacePrefixes:(BOOL)reports {
    _reportsPrefixes = reports;
}
- (BOOL)shouldResolveExternalEntities {
    return _resolvesEntities;
}
- (void)setShouldResolveExternalEntities:(BOOL)resolves {
    _resolvesEntities = resolves;
}
- (NSXMLParserExternalEntityResolvingPolicy)externalEntityResolvingPolicy {
    return _policy;
}
- (void)setExternalEntityResolvingPolicy:(NSXMLParserExternalEntityResolvingPolicy)policy {
    _policy = policy;
}
- (NSSet *)allowedExternalEntityURLs {
    return _allowed;
}
- (void)setAllowedExternalEntityURLs:(NSSet *)urls {
    NSSet *old = _allowed;
    _allowed = [urls copy];
    [old release];
}
- (NSError *)parserError {
    return [[_error retain] autorelease];
}
- (NSString *)publicID {
    return _context ? text(xmlSAX2GetPublicId(_context)) : nil;
}
- (NSString *)systemID {
    return _context ? text(xmlSAX2GetSystemId(_context)) : nil;
}
- (NSInteger)lineNumber {
    return _context ? xmlSAX2GetLineNumber(_context) : 0;
}
- (NSInteger)columnNumber {
    return _context ? xmlSAX2GetColumnNumber(_context) : 0;
}
@end
