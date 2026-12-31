// SPDX-License-Identifier: Apache-2.0
#import <Foundation/NSCoder.h>
#import <Foundation/NSException.h>
#import <Foundation/NSPropertyList.h>
@class NSArray<ObjectType>, NSData, NSMutableData, NSString;
@protocol NSKeyedArchiverDelegate
, NSKeyedUnarchiverDelegate;
NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSExceptionName const NSInvalidArchiveOperationException;
FOUNDATION_EXPORT NSExceptionName const NSInvalidUnarchiveOperationException;
FOUNDATION_EXPORT NSString *const NSKeyedArchiveRootObjectKey;

@interface NSKeyedArchiver : NSCoder
- (instancetype)initRequiringSecureCoding:(BOOL)secure;
+ (nullable NSData *)archivedDataWithRootObject:(id)object requiringSecureCoding:(BOOL)secure error:(NSError **)error;
- (instancetype)init;
- (instancetype)initForWritingWithMutableData:(NSMutableData *)data;
+ (NSData *)archivedDataWithRootObject:(id)object;
+ (BOOL)archiveRootObject:(id)object toFile:(NSString *)path;
@property(nullable, assign) id<NSKeyedArchiverDelegate> delegate;
@property NSPropertyListFormat outputFormat;
@property(readonly, strong) NSData *encodedData;
- (void)finishEncoding;
+ (void)setClassName:(nullable NSString *)name forClass:(Class)aClass;
- (void)setClassName:(nullable NSString *)name forClass:(Class)aClass;
+ (nullable NSString *)classNameForClass:(Class)aClass;
- (nullable NSString *)classNameForClass:(Class)aClass;
@property(readwrite) BOOL requiresSecureCoding;
@end

@interface NSKeyedUnarchiver : NSCoder
- (nullable instancetype)initForReadingFromData:(NSData *)data error:(NSError **)error;
+ (nullable id)unarchivedObjectOfClass:(Class)aClass fromData:(NSData *)data error:(NSError **)error;
+ (nullable NSArray *)unarchivedArrayOfObjectsOfClass:(Class)aClass fromData:(NSData *)data error:(NSError **)error;
+ (nullable NSDictionary *)unarchivedDictionaryWithKeysOfClass:(Class)keyClass
                                                objectsOfClass:(Class)objectClass
                                                      fromData:(NSData *)data
                                                         error:(NSError **)error;
+ (nullable id)unarchivedObjectOfClasses:(NSSet<Class> *)classes fromData:(NSData *)data error:(NSError **)error;
+ (nullable NSArray *)unarchivedArrayOfObjectsOfClasses:(NSSet<Class> *)classes
                                               fromData:(NSData *)data
                                                  error:(NSError **)error;
+ (nullable NSDictionary *)unarchivedDictionaryWithKeysOfClasses:(NSSet<Class> *)keyClasses
                                                objectsOfClasses:(NSSet<Class> *)objectClasses
                                                        fromData:(NSData *)data
                                                           error:(NSError **)error;
- (instancetype)initForReadingWithData:(NSData *)data;
+ (nullable id)unarchiveObjectWithData:(NSData *)data;
+ (nullable id)unarchiveTopLevelObjectWithData:(NSData *)data error:(NSError **)error;
+ (nullable id)unarchiveObjectWithFile:(NSString *)path;
@property(nullable, assign) id<NSKeyedUnarchiverDelegate> delegate;
- (void)finishDecoding;
+ (void)setClass:(nullable Class)aClass forClassName:(NSString *)name;
- (void)setClass:(nullable Class)aClass forClassName:(NSString *)name;
+ (nullable Class)classForClassName:(NSString *)name;
- (nullable Class)classForClassName:(NSString *)name;
@property(readwrite) BOOL requiresSecureCoding;
@property(readwrite) NSDecodingFailurePolicy decodingFailurePolicy;
@end

@protocol NSKeyedArchiverDelegate <NSObject>
@optional
- (nullable id)archiver:(NSKeyedArchiver *)archiver willEncodeObject:(id)object;
- (void)archiver:(NSKeyedArchiver *)archiver didEncodeObject:(nullable id)object;
- (void)archiver:(NSKeyedArchiver *)archiver willReplaceObject:(nullable id)object withObject:(nullable id)replacement;
- (void)archiverWillFinish:(NSKeyedArchiver *)archiver;
- (void)archiverDidFinish:(NSKeyedArchiver *)archiver;
@end

@protocol NSKeyedUnarchiverDelegate <NSObject>
@optional
- (nullable Class)unarchiver:(NSKeyedUnarchiver *)unarchiver
    cannotDecodeObjectOfClassName:(NSString *)name
                  originalClasses:(NSArray<NSString *> *)names;
- (nullable id)unarchiver:(NSKeyedUnarchiver *)unarchiver
          didDecodeObject:(nullable id)NS_RELEASES_ARGUMENT object NS_RETURNS_RETAINED;
- (void)unarchiver:(NSKeyedUnarchiver *)unarchiver willReplaceObject:(id)object withObject:(id)replacement;
- (void)unarchiverWillFinish:(NSKeyedUnarchiver *)unarchiver;
- (void)unarchiverDidFinish:(NSKeyedUnarchiver *)unarchiver;
@end

@interface NSObject (NSKeyedArchiverObjectSubstitution)
@property(nullable, readonly) Class classForKeyedArchiver;
- (nullable id)replacementObjectForKeyedArchiver:(NSKeyedArchiver *)archiver;
+ (NSArray<NSString *> *)classFallbacksForKeyedArchiver;
@end
@interface NSObject (NSKeyedUnarchiverObjectSubstitution)
+ (Class)classForKeyedUnarchiver;
@end

NS_ASSUME_NONNULL_END
