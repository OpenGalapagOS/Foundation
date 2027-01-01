// SPDX-License-Identifier: Apache-2.0
// The settings of a program where cfprefsd keeps them. CFPreferences has what is above: the domains of an app, and
// which of them counts. Without the service it reads and writes the files itself, as before.
#include "ForFoundationOnly.h"
#include <CoreFoundation/CoreFoundation.h>
#include <math.h>
#include <os/lock.h>
#include <stdlib.h>
#include <sys/param.h>
#include <xpc/settings.h>

// A number of 128 bits, which is how CFNumber has one above the largest int64_t.
enum { WIDE_NUMBER = 17 };
typedef struct {
    int64_t high;
    uint64_t low;
} WideNumber;

static xpc_object_t as_value(CFTypeRef object);

static char *text_of(CFStringRef string) {
    CFIndex room = CFStringGetMaximumSizeForEncoding(CFStringGetLength(string), kCFStringEncodingUTF8) + 1;
    char *text = malloc(room);
    if (text && !CFStringGetCString(string, text, room, kCFStringEncodingUTF8)) {
        free(text);
        text = NULL;
    }
    return text;
}

static void add_entry(const void *key, const void *object, void *all) {
    char *text = CFGetTypeID(key) == CFStringGetTypeID() ? text_of(key) : NULL;
    xpc_object_t value = text ? as_value(object) : NULL;
    if (value) {
        xpc_dictionary_set_value(all, text, value);
        xpc_release(value);
    }
    free(text);
}

static void add_element(const void *object, void *all) {
    xpc_object_t value = as_value(object);
    if (value) {
        xpc_array_append_value(all, value);
        xpc_release(value);
    }
}

static xpc_object_t number_value(CFNumberRef number) {
    WideNumber wide;
    double real;
    // The wide one first: asked for 64 bits of a number that has more, CFNumber gives the last ones.
    if (!CFNumberIsFloatType(number) && CFNumberGetValue(number, WIDE_NUMBER, &wide)) {
        if (wide.high == (int64_t)wide.low >> 63) return xpc_int64_create((int64_t)wide.low);
        if (wide.high == 0) return xpc_uint64_create(wide.low);
    }
    CFNumberGetValue(number, kCFNumberDoubleType, &real);
    return xpc_double_create(real);
}

// What an object of a property list is for the service, or NULL for anything else.
static xpc_object_t as_value(CFTypeRef object) {
    CFTypeID type = CFGetTypeID(object);
    xpc_object_t value = NULL;
    if (type == CFStringGetTypeID()) {
        char *text = text_of(object);
        value = text ? xpc_string_create(text) : NULL;
        free(text);
    } else if (type == CFBooleanGetTypeID()) {
        value = xpc_bool_create(CFBooleanGetValue(object));
    } else if (type == CFNumberGetTypeID()) {
        value = number_value(object);
    } else if (type == CFDataGetTypeID()) {
        value = xpc_data_create(CFDataGetBytePtr(object), CFDataGetLength(object));
    } else if (type == CFDateGetTypeID()) {
        // Whole seconds apart from the rest, since a double has not enough digits for both.
        double since = CFDateGetAbsoluteTime(object), whole = floor(since);
        value = xpc_date_create(((int64_t)whole + (int64_t)kCFAbsoluteTimeIntervalSince1970) * (int64_t)NSEC_PER_SEC +
                                llrint((since - whole) * NSEC_PER_SEC));
    } else if (type == CFArrayGetTypeID()) {
        value = xpc_array_create(NULL, 0);
        CFArrayApplyFunction(object, CFRangeMake(0, CFArrayGetCount(object)), add_element, value);
    } else if (type == CFDictionaryGetTypeID()) {
        value = xpc_dictionary_create(NULL, NULL, 0);
        CFDictionaryApplyFunction(object, add_entry, value);
    }
    return value;
}

static CFStringRef string_of(const char *text) {
    return CFStringCreateWithCString(kCFAllocatorSystemDefault, text, kCFStringEncodingUTF8);
}

static CFTypeRef create_object(xpc_object_t value) {
    const CFAllocatorRef own = kCFAllocatorSystemDefault;
    xpc_type_t type = xpc_get_type(value);
    if (type == XPC_TYPE_STRING) return string_of(xpc_string_get_string_ptr(value));
    if (type == XPC_TYPE_BOOL) return CFRetain(xpc_bool_get_value(value) ? kCFBooleanTrue : kCFBooleanFalse);
    if (type == XPC_TYPE_INT64) return CFNumberCreate(own, kCFNumberSInt64Type, &(int64_t){xpc_int64_get_value(value)});
    if (type == XPC_TYPE_UINT64) {
        return CFNumberCreate(own, WIDE_NUMBER, &(WideNumber){0, xpc_uint64_get_value(value)});
    }
    if (type == XPC_TYPE_DOUBLE) {
        return CFNumberCreate(own, kCFNumberDoubleType, &(double){xpc_double_get_value(value)});
    }
    if (type == XPC_TYPE_DATA) return CFDataCreate(own, xpc_data_get_bytes_ptr(value), xpc_data_get_length(value));
    if (type == XPC_TYPE_DATE) {
        int64_t since = xpc_date_get_value(value), whole = since / (int64_t)NSEC_PER_SEC;
        return CFDateCreate(own, (double)(whole - (int64_t)kCFAbsoluteTimeIntervalSince1970) +
                                     (double)(since % (int64_t)NSEC_PER_SEC) / NSEC_PER_SEC);
    }
    if (type == XPC_TYPE_ARRAY) {
        CFMutableArrayRef all = CFArrayCreateMutable(own, 0, &kCFTypeArrayCallBacks);
        xpc_array_apply(value, ^bool(size_t at, xpc_object_t one) {
            CFTypeRef object = create_object(one);
            if (object) {
                CFArrayAppendValue(all, object);
                CFRelease(object);
            }
            return true;
        });
        return all;
    }
    if (type == XPC_TYPE_DICTIONARY) {
        CFMutableDictionaryRef all =
            CFDictionaryCreateMutable(own, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
        xpc_dictionary_apply(value, ^bool(const char *key, xpc_object_t one) {
            CFStringRef name = string_of(key);
            CFTypeRef object = name ? create_object(one) : NULL;
            if (object) {
                CFDictionarySetValue(all, name, object);
                CFRelease(object);
            }
            if (name) CFRelease(name);
            return true;
        });
        return all;
    }
    return NULL;
}

// The domains that the service has for this program. They stay.
static struct known {
    struct known *next;
    xpc_settings_t settings;
} *known;
static os_unfair_lock known_lock = OS_UNFAIR_LOCK_INIT;

static xpc_settings_t settings_at(CFURLRef url) {
    char path[MAXPATHLEN];
    return CFURLGetFileSystemRepresentation(url, true, (UInt8 *)path, sizeof(path)) ? xpc_settings_open(path) : NULL;
}

static void *create_domain(CFAllocatorRef allocator, CFTypeRef url) {
    xpc_settings_t settings = settings_at(url);
    os_unfair_lock_lock(&known_lock);
    struct known *one = known;
    while (one && one->settings != settings) one = one->next;
    if (!one && (one = malloc(sizeof(*one)))) {
        *one = (struct known){known, settings};
        known = one;
    }
    os_unfair_lock_unlock(&known_lock);
    return settings;
}

static void free_domain(CFAllocatorRef allocator, CFTypeRef url, void *domain) {}

static CFTypeRef copy_value(CFTypeRef url, void *domain, CFStringRef key) {
    char *name = text_of(key);
    xpc_object_t value = name ? xpc_settings_copy_value(domain, name) : NULL;
    CFTypeRef object = value ? create_object(value) : NULL;
    if (value) xpc_release(value);
    free(name);
    return object;
}

static void set_value(CFTypeRef url, void *domain, CFStringRef key, CFTypeRef object) {
    char *name = text_of(key);
    xpc_object_t value = object ? as_value(object) : NULL;
    if (name && (value || !object)) {
        xpc_object_t is = xpc_settings_copy_value(domain, name);
        // To set what is there already is no change, for others least of all.
        if (is != value && !(is && value && xpc_equal(is, value))) xpc_settings_set_value(domain, name, value);
        if (is) xpc_release(is);
    }
    if (value) xpc_release(value);
    free(name);
}

static Boolean synchronize(CFTypeRef url, void *domain) { return xpc_settings_wait(domain) == 0; }

static CFDictionaryRef copy_all(CFTypeRef url, void *domain) {
    xpc_object_t all = xpc_settings_copy_all(domain);
    CFDictionaryRef objects = create_object(all);
    xpc_release(all);
    return objects;
}

// Gives the keys and then the values, which stay for as long as the caller has them no longer than the pool.
static void get_all(CFAllocatorRef allocator, CFTypeRef url, void *domain, void **buffer[], CFIndex *count) {
    CFDictionaryRef all = CFAutorelease(copy_all(url, domain));
    CFIndex has = CFDictionaryGetCount(all), room = *count;
    *count = has;
    if (!buffer) return;
    if (has > room) {
        if (allocator == kCFAllocatorNull) return;
        *buffer = CFAllocatorReallocate(allocator, *buffer, has * 2 * sizeof(void *), 0);
    }
    if (*buffer) CFDictionaryGetKeysAndValues(all, (const void **)*buffer, (const void **)*buffer + has);
}

static void set_readable_by_all(CFTypeRef url, void *domain, Boolean readable) {
    xpc_settings_set_readable_by_all(domain, readable);
}

static const _CFPreferencesDomainCallBacks service = {
    create_domain, free_domain, copy_value, set_value, synchronize, get_all, copy_all, set_readable_by_all,
};

// What does the work for the settings at `url`: the service, or NULL where there is none.
CF_PRIVATE const _CFPreferencesDomainCallBacks *__CFPreferencesServiceForURL(CFURLRef url) {
    return settings_at(url) ? &service : NULL;
}

// Another number each time one of the domains of the service may have changed. 0 where it has none.
CF_EXPORT uint64_t _CFPreferencesServiceVersion(void) {
    uint64_t version = 0;
    os_unfair_lock_lock(&known_lock);
    struct known *one = known;
    os_unfair_lock_unlock(&known_lock);
    for (; one; one = one->next) version += xpc_settings_get_version(one->settings);
    return version;
}
