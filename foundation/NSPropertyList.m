// SPDX-License-Identifier: Apache-2.0
// Property lists as data. CoreFoundation reads and writes them.
#import "common.h"

@implementation NSPropertyListSerialization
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
