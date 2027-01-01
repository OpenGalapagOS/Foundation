// SPDX-License-Identifier: Apache-2.0
// Property lists as data. CoreFoundation reads and writes them.
#import "common.h"

NSData *_NSDataOfStream(NSInputStream *stream, NSError **error) {
    NSMutableData *data = [NSMutableData data];
    uint8_t buffer[4096];
    NSInteger count;
    while ((count = [stream read:buffer maxLength:sizeof(buffer)]) > 0)
        [data appendBytes:buffer length:(NSUInteger)count];
    if (count < 0 && error) *error = stream.streamError;
    return count < 0 ? nil : data;
}
NSInteger _NSDataToStream(NSData *data, NSOutputStream *stream, NSError **error) {
    const uint8_t *bytes = data.bytes;
    for (NSUInteger sent = 0; data && sent < data.length;) {
        NSInteger count = [stream write:bytes + sent maxLength:data.length - sent];
        if (count <= 0) {
            if (error) *error = stream.streamError;
            return 0;
        }
        sent += (NSUInteger)count;
    }
    return (NSInteger)data.length;
}

@implementation NSPropertyListSerialization
+ (NSInteger)writePropertyList:(id)list
                      toStream:(NSOutputStream *)stream
                        format:(NSPropertyListFormat)format
                       options:(NSPropertyListWriteOptions)options
                         error:(NSError **)error {
    return _NSDataToStream([self dataWithPropertyList:list format:format options:options error:error], stream, error);
}
+ (id)propertyListWithStream:(NSInputStream *)stream
                     options:(NSPropertyListReadOptions)options
                      format:(NSPropertyListFormat *)format
                       error:(NSError **)error {
    NSData *data = _NSDataOfStream(stream, error);
    return data ? [self propertyListWithData:data options:options format:format error:error] : nil;
}
+ (BOOL)propertyList:(id)list isValidForFormat:(NSPropertyListFormat)format {
    return list && CFPropertyListIsValid(list, (CFPropertyListFormat)format);
}
+ (NSData *)dataWithPropertyList:(id)list
                          format:(NSPropertyListFormat)format
                         options:(NSPropertyListWriteOptions)options
                           error:(NSError **)error {
    CHECK(list, "there is no property list");
    CFErrorRef failed = NULL;
    NSData *data = [(id)CFPropertyListCreateData(NULL, list, (CFPropertyListFormat)format, 0, &failed) autorelease];
    [(id)failed autorelease];
    if (!data && error) *error = (NSError *)failed;
    return data;
}
+ (id)propertyListWithData:(NSData *)data
                   options:(NSPropertyListReadOptions)options
                    format:(NSPropertyListFormat *)format
                     error:(NSError **)error {
    CFErrorRef failed = NULL;
    CFPropertyListFormat its = 0;
    id list =
        data ? [(id)CFPropertyListCreateWithData(NULL, (CFDataRef)data, options, &its, &failed) autorelease] : nil;
    [(id)failed autorelease];
    if (list && format) *format = (NSPropertyListFormat)its;
    if (!list && error)
        *error = failed ? (NSError *)failed
                        : [NSError errorWithDomain:NSCocoaErrorDomain code:NSPropertyListReadCorruptError userInfo:nil];
    return list;
}
@end
