// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSObject.h>
@class NSArray<ObjectType>, NSData, NSDictionary<KeyType, ObjectType>, NSError, NSSet<ObjectType>, NSString;
NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, NSDecodingFailurePolicy) {
    NSDecodingFailurePolicyRaiseException,
    NSDecodingFailurePolicySetErrorAndReturn
};

@interface NSCoder : NSObject
- (void)encodeValueOfObjCType:(const char *)type at:(const void *)value;
- (void)encodeDataObject:(NSData *)data;
- (nullable NSData *)decodeDataObject;
- (void)decodeValueOfObjCType:(const char *)type at:(void *)value size:(NSUInteger)size;
- (NSInteger)versionForClassName:(NSString *)name;
@end

@interface NSCoder (NSExtendedCoder)
- (void)encodeObject:(nullable id)object;
- (void)encodeRootObject:(id)object;
- (void)encodeBycopyObject:(nullable id)object;
- (void)encodeByrefObject:(nullable id)object;
- (void)encodeConditionalObject:(nullable id)object;
- (void)encodeValuesOfObjCTypes:(const char *)types, ...;
- (void)encodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(const void *)array;
- (void)encodeBytes:(nullable const void *)bytes length:(NSUInteger)length;
- (nullable id)decodeObject;
- (nullable id)decodeTopLevelObjectAndReturnError:(NSError **)error;
- (void)decodeValuesOfObjCTypes:(const char *)types, ...;
- (void)decodeArrayOfObjCType:(const char *)type count:(NSUInteger)count at:(void *)array;
- (nullable void *)decodeBytesWithReturnedLength:(NSUInteger *)length NS_RETURNS_INNER_POINTER;
- (void)encodePropertyList:(id)list;
- (nullable id)decodePropertyList;
@property(readonly) unsigned int systemVersion;
@property(readonly) BOOL allowsKeyedCoding;
- (void)encodeObject:(nullable id)object forKey:(NSString *)key;
- (void)encodeConditionalObject:(nullable id)object forKey:(NSString *)key;
- (void)encodeBool:(BOOL)value forKey:(NSString *)key;
- (void)encodeInt:(int)value forKey:(NSString *)key;
- (void)encodeInt32:(int32_t)value forKey:(NSString *)key;
- (void)encodeInt64:(int64_t)value forKey:(NSString *)key;
- (void)encodeFloat:(float)value forKey:(NSString *)key;
- (void)encodeDouble:(double)value forKey:(NSString *)key;
- (void)encodeBytes:(nullable const uint8_t *)bytes length:(NSUInteger)length forKey:(NSString *)key;
- (BOOL)containsValueForKey:(NSString *)key;
- (nullable id)decodeObjectForKey:(NSString *)key;
- (nullable id)decodeTopLevelObjectForKey:(NSString *)key error:(NSError **)error;
- (BOOL)decodeBoolForKey:(NSString *)key;
- (int)decodeIntForKey:(NSString *)key;
- (int32_t)decodeInt32ForKey:(NSString *)key;
- (int64_t)decodeInt64ForKey:(NSString *)key;
- (float)decodeFloatForKey:(NSString *)key;
- (double)decodeDoubleForKey:(NSString *)key;
- (nullable const uint8_t *)decodeBytesForKey:(NSString *)key
                               returnedLength:(nullable NSUInteger *)length NS_RETURNS_INNER_POINTER;
- (void)encodeInteger:(NSInteger)value forKey:(NSString *)key;
- (NSInteger)decodeIntegerForKey:(NSString *)key;
@property(readonly) BOOL requiresSecureCoding;
- (nullable id)decodeObjectOfClass:(Class)aClass forKey:(NSString *)key;
- (nullable id)decodeTopLevelObjectOfClass:(Class)aClass forKey:(NSString *)key error:(NSError **)error;
- (nullable NSArray *)decodeArrayOfObjectsOfClass:(Class)aClass forKey:(NSString *)key;
- (nullable NSDictionary *)decodeDictionaryWithKeysOfClass:(Class)keyClass
                                            objectsOfClass:(Class)objectClass
                                                    forKey:(NSString *)key;
- (nullable id)decodeObjectOfClasses:(nullable NSSet<Class> *)classes forKey:(NSString *)key;
- (nullable id)decodeTopLevelObjectOfClasses:(nullable NSSet<Class> *)classes
                                      forKey:(NSString *)key
                                       error:(NSError **)error;
- (nullable NSArray *)decodeArrayOfObjectsOfClasses:(NSSet<Class> *)classes forKey:(NSString *)key;
- (nullable NSDictionary *)decodeDictionaryWithKeysOfClasses:(NSSet<Class> *)keyClasses
                                            objectsOfClasses:(NSSet<Class> *)objectClasses
                                                      forKey:(NSString *)key;
- (nullable id)decodePropertyListForKey:(NSString *)key;
@property(nullable, readonly, copy) NSSet<Class> *allowedClasses;
- (void)failWithError:(NSError *)error;
@property(readonly) NSDecodingFailurePolicy decodingFailurePolicy;
@property(nullable, readonly, copy) NSError *error;
@end

NS_ASSUME_NONNULL_END
