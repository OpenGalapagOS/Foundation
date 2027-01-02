// SPDX-License-Identifier: Apache-2.0
//
// The methods from before a text in C said which encoding it is in. Programs still call them.
#import <Foundation/Foundation.h>

#include <string.h>

@implementation NSString (NSStringDeprecated)
- (const char *)cString {
    const char *text = [self cStringUsingEncoding:[NSString defaultCStringEncoding]];
    if (!text)
        [NSException raise:NSCharacterConversionException
                    format:@"%@: a character has no place in the encoding of C strings", NSStringFromSelector(_cmd)];
    return text;
}
- (const char *)lossyCString {
    NSMutableData *text = [[[self dataUsingEncoding:[NSString defaultCStringEncoding]
                               allowLossyConversion:YES] mutableCopy] autorelease];
    [text increaseLengthBy:1];
    return [text bytes];
}
- (NSUInteger)cStringLength {
    return [self lengthOfBytesUsingEncoding:[NSString defaultCStringEncoding]];
}
- (void)getCString:(char *)buffer {
    strcpy(buffer, [self cString]);
}
- (void)getCString:(char *)buffer maxLength:(NSUInteger)length {
    // The length does not count the 0 at the end.
    strlcpy(buffer, [self cString], length + 1);
}
- (instancetype)initWithCString:(const char *)text {
    return [self initWithCString:text encoding:[NSString defaultCStringEncoding]];
}
- (instancetype)initWithCString:(const char *)text length:(NSUInteger)length {
    return [self initWithBytes:text length:length encoding:[NSString defaultCStringEncoding]];
}
- (instancetype)initWithCStringNoCopy:(char *)text length:(NSUInteger)length freeWhenDone:(BOOL)free {
    return [self initWithBytesNoCopy:text
                              length:length
                            encoding:[NSString defaultCStringEncoding]
                        freeWhenDone:free];
}
+ (instancetype)stringWithCString:(const char *)text {
    return [[[self alloc] initWithCString:text] autorelease];
}
+ (instancetype)stringWithCString:(const char *)text length:(NSUInteger)length {
    return [[[self alloc] initWithCString:text length:length] autorelease];
}
- (instancetype)initWithContentsOfFile:(NSString *)path {
    return [self initWithContentsOfFile:path usedEncoding:NULL error:NULL];
}
- (instancetype)initWithContentsOfURL:(NSURL *)url {
    return [self initWithContentsOfURL:url usedEncoding:NULL error:NULL];
}
+ (instancetype)stringWithContentsOfFile:(NSString *)path {
    return [[[self alloc] initWithContentsOfFile:path] autorelease];
}
+ (instancetype)stringWithContentsOfURL:(NSURL *)url {
    return [[[self alloc] initWithContentsOfURL:url] autorelease];
}
- (BOOL)writeToFile:(NSString *)path atomically:(BOOL)whole {
    return [self writeToURL:[NSURL fileURLWithPath:path] atomically:whole];
}
- (BOOL)writeToURL:(NSURL *)url atomically:(BOOL)whole {
    NSStringEncoding encoding = [NSString defaultCStringEncoding];
    if (![self canBeConvertedToEncoding:encoding]) encoding = NSUnicodeStringEncoding;
    return [self writeToURL:url atomically:whole encoding:encoding error:NULL];
}
- (void)getCharacters:(unichar *)buffer {
    [self getCharacters:buffer range:NSMakeRange(0, [self length])];
}
@end
