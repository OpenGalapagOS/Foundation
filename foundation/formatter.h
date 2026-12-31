// SPDX-License-Identifier: Apache-2.0
// What the formatters have in common: a formatter of CoreFoundation's, made when it is needed from what was set.
#import "common.h"
#include <os/lock.h>

struct __NSFormatterState {
    os_unfair_lock lock;
    // CoreFoundation's formatter, or nothing after a change.
    CFTypeRef formatter;
    // What was set, by the name of the property.
    NSMutableDictionary *set;
};
static inline struct __NSFormatterState *_NSStateMake(NSDictionary *set) {
    struct __NSFormatterState *state = calloc(1, sizeof(*state));
    state->set = set ? [set mutableCopy] : [[NSMutableDictionary alloc] init];
    return state;
}
static inline void _NSStateFree(struct __NSFormatterState *state) {
    if (!state) return;
    if (state->formatter) CFRelease(state->formatter);
    [state->set release];
    free(state);
}
static inline id _NSStateGet(struct __NSFormatterState *state, NSString *key) {
    os_unfair_lock_lock(&state->lock);
    id value = [[state->set objectForKey:key] retain];
    os_unfair_lock_unlock(&state->lock);
    return [value autorelease];
}
static inline void _NSStateSet(struct __NSFormatterState *state, NSString *key, id value) {
    value = [value copy];
    os_unfair_lock_lock(&state->lock);
    if (value)
        [state->set setObject:value forKey:key];
    else
        [state->set removeObjectForKey:key];
    CFTypeRef old = state->formatter;
    state->formatter = NULL;
    os_unfair_lock_unlock(&state->lock);
    if (old) CFRelease(old);
    [value release];
}

// What was set, in an archive and out of it. Values that the formatter can not have are left out.
__attribute__((visibility("hidden"))) void _NSStateEncode(struct __NSFormatterState *state, NSCoder *coder);
__attribute__((visibility("hidden"))) void _NSStateDecode(struct __NSFormatterState *state, NSCoder *coder);

// Properties of the formatter that CoreFoundation keeps: one that was not set is asked of its formatter.
#define _NS_OBJECT(type, name, Name, key) \
    -(type)name { \
        return [self _property:(NSString *)key]; \
    } \
    -(void)set##Name : (type)value { \
        _NSStateSet(_state, (NSString *)key, value); \
    }
#define _NS_NUMBER(type, name, Name, key) \
    -(type)name { \
        return (type)[[self _property:(NSString *)key] unsignedIntegerValue]; \
    } \
    -(void)set##Name : (type)value { \
        _NSStateSet(_state, (NSString *)key, @(value)); \
    }
#define _NS_TRUTH(name, Name, key) \
    -(BOOL)name { \
        return [[self _property:(NSString *)key] boolValue]; \
    } \
    -(void)set##Name : (BOOL)value { \
        _NSStateSet(_state, (NSString *)key, value ? @YES : @NO); \
    }
// And those that only Foundation knows, with what each is before it is set.
#define _NS_OWN(type, name, Name, first) \
    -(type)name { \
        type value = _NSStateGet(_state, @"" #name); \
        return value ? value : first; \
    } \
    -(void)set##Name : (type)value { \
        _NSStateSet(_state, @"" #name, value); \
    }
#define _NS_OWN_NUMBER(type, name, Name, first) \
    -(type)name { \
        NSNumber *value = _NSStateGet(_state, @"" #name); \
        return value ? (type)[value integerValue] : first; \
    } \
    -(void)set##Name : (type)value { \
        _NSStateSet(_state, @"" #name, @((NSInteger)value)); \
    }
