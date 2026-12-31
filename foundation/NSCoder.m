// SPDX-License-Identifier: Apache-2.0
// Objects written down to be made again. What all coders have in common.
#import "coder.h"

@implementation NSCoder
- (void)encodeValueOfObjCType:(const char *)type at:(const void *)value {
    ABSTRACT;
}
- (void)decodeValueOfObjCType:(const char *)type at:(void *)value size:(NSUInteger)size {
    ABSTRACT;
}
- (void)encodeDataObject:(NSData *)data {
    ABSTRACT;
}
- (NSData *)decodeDataObject {
    ABSTRACT;
}
- (NSInteger)versionForClassName:(NSString *)name {
    ABSTRACT;
}
@end

// The size of what a type stands for, and the type after it.
static const char *after(const char *type, NSUInteger *size) { return NSGetSizeAndAlignment(type, size, NULL); }

@implementation NSCoder (NSExtendedCoder)
- (void)encodeObject:(id)object {
    [self encodeValueOfObjCType:@encode(id) at:&object];
}
- (void)encodeRootObject:(id)object {
    [self encodeObject:object];
}
- (void)encodeBycopyObject:(id)object {
    [self encodeObject:object];
}
- (void)encodeByrefObject:(id)object {
    [self encodeObject:object];
}
- (void)encodeConditionalObject:(id)object {
    [self encodeObject:object];
}
- (void)encodeValuesOfObjCTypes:(const char *)types, ... {
    va_list values;
    va_start(values, types);
    for (NSUInteger size; *types;) {
        const char *next = after(types, &size);
        [self encodeValueOfObjCType:types at:va_arg(values, const void *)];
        types = next;
    }
    va_end(values);
}
- (void)decodeValuesOfObjCTypes:(const char *)types, ... {
    va_list values;
    va_start(values, types);
    for (NSUInteger size; *types;) {
        const char *next = after(types, &size);
        [self decodeValueOfObjCType:types at:va_arg(values, void *) size:size];
        types = next;
    }
    va_end(values);
}
- (void)encodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(const void *)array {
    NSUInteger size;
    after(type, &size);
    for (NSUInteger one = 0; one < count; one++) [self encodeValueOfObjCType:type at:(const char *)array + one * size];
}
- (void)decodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(void *)array {
    NSUInteger size;
    after(type, &size);
    for (NSUInteger one = 0; one < count; one++)
        [self decodeValueOfObjCType:type at:(char *)array + one * size size:size];
}
- (void)encodeBytes:(const void *)bytes length:(NSUInteger)length {
    [self encodeDataObject:[NSData dataWithBytes:bytes length:length]];
}
- (void *)decodeBytesWithReturnedLength:(NSUInteger *)length {
    NSData *data = [self decodeDataObject];
    *length = [data length];
    return (void *)[data bytes];
}
- (id)decodeObject {
    // It comes with a reference, as every value that is read into its place.
    id object = nil;
    [self decodeValueOfObjCType:@encode(id) at:&object size:sizeof(object)];
    return [object autorelease];
}
- (void)encodePropertyList:(id)list {
    [self encodeObject:list];
}
- (id)decodePropertyList {
    return [self decodeObject];
}
- (unsigned int)systemVersion {
    return 2000;
}
- (BOOL)allowsKeyedCoding {
    return NO;
}
- (BOOL)requiresSecureCoding {
    return NO;
}
- (NSSet *)allowedClasses {
    return nil;
}
- (NSDecodingFailurePolicy)decodingFailurePolicy {
    return NSDecodingFailurePolicyRaiseException;
}
- (NSError *)error {
    return nil;
}
- (void)failWithError:(NSError *)error {
    NSString *what = [[error userInfo] objectForKey:NSDebugDescriptionErrorKey];
    [NSException raise:NSInvalidUnarchiveOperationException format:@"%@", what ? what : [error localizedDescription]];
}

#define WITH_KEYS(message) \
    -(void)message { \
        ABSTRACT; \
    }
// clang-format off
WITH_KEYS(encodeObject:(id)object forKey:(NSString *)key)
WITH_KEYS(encodeBool:(BOOL)value forKey:(NSString *)key)
WITH_KEYS(encodeInt64:(int64_t)value forKey:(NSString *)key)
WITH_KEYS(encodeInt32:(int32_t)value forKey:(NSString *)key)
WITH_KEYS(encodeFloat:(float)value forKey:(NSString *)key)
WITH_KEYS(encodeDouble:(double)value forKey:(NSString *)key)
WITH_KEYS(encodeBytes:(const uint8_t *)bytes length:(NSUInteger)length forKey:(NSString *)key)
// clang-format on
- (void)encodeConditionalObject:(id)object forKey:(NSString *)key {
    [self encodeObject:object forKey:key];
}
- (void)encodeInt:(int)value forKey:(NSString *)key {
    [self encodeInt32:value forKey:key];
}
- (void)encodeInteger:(NSInteger)value forKey:(NSString *)key {
    [self encodeInt64:value forKey:key];
}
- (BOOL)containsValueForKey:(NSString *)key {
    ABSTRACT;
}
- (id)decodeObjectForKey:(NSString *)key {
    ABSTRACT;
}
- (BOOL)decodeBoolForKey:(NSString *)key {
    ABSTRACT;
}
- (int64_t)decodeInt64ForKey:(NSString *)key {
    ABSTRACT;
}
- (int32_t)decodeInt32ForKey:(NSString *)key {
    ABSTRACT;
}
- (float)decodeFloatForKey:(NSString *)key {
    ABSTRACT;
}
- (double)decodeDoubleForKey:(NSString *)key {
    ABSTRACT;
}
- (const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)length {
    ABSTRACT;
}
- (int)decodeIntForKey:(NSString *)key {
    return [self decodeInt32ForKey:key];
}
- (NSInteger)decodeIntegerForKey:(NSString *)key {
    return [self decodeInt64ForKey:key];
}
- (id)decodeObjectOfClasses:(NSSet *)classes forKey:(NSString *)key {
    return [self decodeObjectForKey:key];
}
- (id)decodeObjectOfClass:(Class)class forKey:(NSString *)key {
    return [self decodeObjectOfClasses:class ? [NSSet setWithObject:class] : nil forKey:key];
}
- (id)decodePropertyListForKey:(NSString *)key {
    NSSet *classes = [NSSet setWithObjects:[NSString class], [NSNumber class], [NSData class], [NSDate class],
                                           [NSArray class], [NSDictionary class], nil];
    return [self decodeObjectOfClasses:classes forKey:key];
}

static BOOL all_are(id<NSFastEnumeration> objects, NSSet *classes) {
    for (id one in objects) {
        BOOL is = NO;
        for (Class class in classes) is = is || [one isKindOfClass:class];
        if (!is) return NO;
    }
    return YES;
}
- (void)_failForKey:(NSString *)key {
    NSString *what = [NSString stringWithFormat:@"value for key '%@' holds an object of an unexpected class", key];
    [self failWithError:[NSError errorWithDomain:NSCocoaErrorDomain
                                            code:NSCoderReadCorruptError
                                        userInfo:@{NSDebugDescriptionErrorKey : what}]];
}
- (NSArray *)decodeArrayOfObjectsOfClasses:(NSSet *)classes forKey:(NSString *)key {
    NSArray *array = [self decodeObjectOfClasses:[classes setByAddingObject:[NSArray class]] forKey:key];
    if (!array || ([array isKindOfClass:[NSArray class]] && all_are(array, classes))) return array;
    [self _failForKey:key];
    return nil;
}
- (NSArray *)decodeArrayOfObjectsOfClass:(Class)class forKey:(NSString *)key {
    return [self decodeArrayOfObjectsOfClasses:[NSSet setWithObject:class] forKey:key];
}
- (NSDictionary *)decodeDictionaryWithKeysOfClasses:(NSSet *)keys
                                   objectsOfClasses:(NSSet *)objects
                                             forKey:(NSString *)key {
    NSSet *classes = [[keys setByAddingObjectsFromSet:objects] setByAddingObject:[NSDictionary class]];
    NSDictionary *its = [self decodeObjectOfClasses:classes forKey:key];
    if (!its ||
        ([its isKindOfClass:[NSDictionary class]] && all_are(its, keys) && all_are([its objectEnumerator], objects)))
        return its;
    [self _failForKey:key];
    return nil;
}
- (NSDictionary *)decodeDictionaryWithKeysOfClass:(Class)keys objectsOfClass:(Class)objects forKey:(NSString *)key {
    return [self decodeDictionaryWithKeysOfClasses:[NSSet setWithObject:keys]
                                  objectsOfClasses:[NSSet setWithObject:objects]
                                            forKey:key];
}

// What throws on the way becomes an error.
static id top_level(NSCoder *coder, NSError **error, id (^decode)(void)) {
    NSError *failed = nil;
    id object = nil;
    @try {
        object = decode();
        failed = [coder error];
    } @catch (NSException *exception) {
        NSString *why = [exception reason];
        failed = [NSError errorWithDomain:NSCocoaErrorDomain
                                     code:NSCoderReadCorruptError
                                 userInfo:why ? @{NSDebugDescriptionErrorKey : why} : nil];
    }
    if (!failed) return object;
    if (error) *error = failed;
    return nil;
}
- (id)decodeTopLevelObjectAndReturnError:(NSError **)error {
    return top_level(self, error, ^{ return [self decodeObject]; });
}
- (id)decodeTopLevelObjectForKey:(NSString *)key error:(NSError **)error {
    return top_level(self, error, ^{ return [self decodeObjectForKey:key]; });
}
- (id)decodeTopLevelObjectOfClass:(Class)class forKey:(NSString *)key error:(NSError **)error {
    return top_level(self, error, ^{ return [self decodeObjectOfClass:class forKey:key]; });
}
- (id)decodeTopLevelObjectOfClasses:(NSSet *)classes forKey:(NSString *)key error:(NSError **)error {
    return top_level(self, error, ^{ return [self decodeObjectOfClasses:classes forKey:key]; });
}
@end

// "NS.objects" becomes "NS.object.0" and so on.
static NSString *numbered(NSString *key, NSUInteger number) {
    return [[key substringToIndex:[key length] - 1] stringByAppendingFormat:@".%lu", number];
}
@implementation NSCoder (NSCollections)
- (void)_encodeArrayOfObjects:(NSArray *)objects forKey:(NSString *)key {
    NSUInteger number = 0;
    for (id one in objects) [self encodeObject:one forKey:numbered(key, number++)];
}
- (NSArray *)_decodeArrayOfObjectsForKey:(NSString *)key {
    NSMutableArray *objects = [NSMutableArray array];
    for (NSString *one = numbered(key, 0); [self containsValueForKey:one]; one = numbered(key, [objects count])) {
        id object = [self decodeObjectOfClasses:[self allowedClasses] forKey:one];
        if (!object) return nil;
        [objects addObject:object];
    }
    return objects;
}
- (void)_encodeValue:(id)value forKey:(NSString *)key {
    [self encodeObject:value forKey:key];
}
- (id)_decodeValueOfClass:(Class)class forKey:(NSString *)key {
    return [self decodeObjectOfClass:class forKey:key];
}
- (id)_decodePartForKey:(NSString *)key classes:(Class)class, ... {
    NSMutableSet *classes = [NSMutableSet setWithObjects:[NSString class], [NSNumber class], [NSData class],
                                                         [NSDate class], [NSArray class], [NSDictionary class], nil];
    [classes unionSet:[self allowedClasses]];
    va_list more;
    va_start(more, class);
    for (; class; class = va_arg(more, Class)) [classes addObject:class];
    va_end(more);
    return [self decodeObjectOfClasses:classes forKey:key];
}
@end

BOOL _NSIsSecure(Class class) {
    if (![class conformsToProtocol:@protocol(NSSecureCoding)] || ![class supportsSecureCoding]) return NO;
    // One that changed how it is made and did not say again that it is careful, is not.
    Method makes = class_getInstanceMethod(class, @selector(initWithCoder:));
    Method says = class_getClassMethod(class, @selector(supportsSecureCoding));
    while (class) {
        Class above = class_getSuperclass(class);
        if (class_getClassMethod(above, @selector(supportsSecureCoding)) != says) return YES;
        if (class_getInstanceMethod(above, @selector(initWithCoder:)) != makes) return NO;
        class = above;
    }
    return YES;
}

extern Boolean _CFValueCanChange(CFTypeRef value);

@implementation NSObject (NSCoderMethods)
+ (NSInteger)version {
    return class_getVersion(self);
}
+ (void)setVersion:(NSInteger)version {
    class_setVersion(self, (int)version);
}
- (Class)classForCoder {
    // A class that a program can not name is not written down, but the one it stands for.
    Class class = [self class];
    BOOL is_value = !strncmp(class_getName(class), "__NSCF", 6);
    while (!strncmp(class_getName(class), "__NS", 4)) class = class_getSuperclass(class);
    if (is_value && !strncmp(class_getName(class), "NSMutable", 9) && !_CFValueCanChange(self))
        class = class_getSuperclass(class);
    return class;
}
- (id)replacementObjectForCoder:(NSCoder *)coder {
    return self;
}
- (id)awakeAfterUsingCoder:(NSCoder *)coder {
    return self;
}
@end
