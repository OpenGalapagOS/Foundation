// SPDX-License-Identifier: Apache-2.0
// What the archivers have for the classes of Foundation alone.
#import "common.h"

@interface NSCoder (NSCollections)
// Lists of objects under one key, which only those with keys can write.
- (void)_encodeArrayOfObjects:(NSArray *)objects forKey:(NSString *)key;
// The classes that are allowed around the list are allowed in it.
- (NSArray *)_decodeArrayOfObjectsForKey:(NSString *)key;
// A text or data that stands in the object itself and not as an object of its own.
- (void)_encodeValue:(id)value forKey:(NSString *)key;
- (id)_decodeValueOfClass:(Class)class forKey:(NSString *)key;
// An object of the classes that are allowed around it, of those of a property list, or of these.
- (id)_decodePartForKey:(NSString *)key classes:(Class)class, ... NS_REQUIRES_NIL_TERMINATION;
@end

// Whether objects of a class may be made from data of anyone: the class that has the way to make them says so.
extern BOOL _NSIsSecure(Class class) __attribute__((visibility("hidden")));
