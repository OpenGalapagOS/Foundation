// SPDX-License-Identifier: Apache-2.0
// What reading, setting and observing values by their names have in common.
#import "common.h"

// A message with the name of a key in it: `%@` for the key as it is, and `%K` for it with a capital.
__attribute__((visibility("hidden"))) SEL _NSKeyMessage(const char *format, NSString *key);
// A value as an object, and an object as the value it was made of. False where the object is not of the kind.
__attribute__((visibility("hidden"))) id _NSBoxed(const char *type, const void *value);
__attribute__((visibility("hidden"))) BOOL _NSUnboxed(const char *type, id object, void *value);

// The first type of a kind, without what says how it goes.
static inline char _NSKind(const char *type) {
    while (*type && strchr("rnNoORVA", *type)) type++;
    return *type;
}

// Makes a change to the value of a key, and tells those who watch it. Not where the class says it does so itself, and
// not within another such change of the same key, which tells of it already. `what` is the indexes of the change, or
// the objects of a change to a set.
__attribute__((visibility("hidden"))) void _NSSay(id object, NSString *key, NSKeyValueChange kind, id what,
                                                  void (^change)(void));
__attribute__((visibility("hidden"))) void _NSSaySet(id object, NSString *key, NSKeyValueSetMutationKind kind,
                                                     NSSet *what, void (^change)(void));
