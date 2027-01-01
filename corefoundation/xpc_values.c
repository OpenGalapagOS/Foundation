// SPDX-License-Identifier: Apache-2.0
#include "xpc_values.h"
#include <math.h>
#include <stdlib.h>

// A number of 128 bits, which is how CFNumber has one above the largest int64_t.
enum { WIDE_NUMBER = 17 };
typedef struct {
    int64_t high;
    uint64_t low;
} WideNumber;

char *_CFXPCCreateText(CFStringRef string) {
    CFIndex room = CFStringGetMaximumSizeForEncoding(CFStringGetLength(string), kCFStringEncodingUTF8) + 1;
    char *text = malloc(room);
    if (text && !CFStringGetCString(string, text, room, kCFStringEncodingUTF8)) {
        free(text);
        text = NULL;
    }
    return text;
}

static void add_entry(const void *key, const void *object, void *all) {
    char *text = CFGetTypeID(key) == CFStringGetTypeID() ? _CFXPCCreateText(key) : NULL;
    xpc_object_t value = text ? _CFXPCCreateValue(object) : NULL;
    if (value) {
        xpc_dictionary_set_value(all, text, value);
        xpc_release(value);
    }
    free(text);
}

static void add_element(const void *object, void *all) {
    xpc_object_t value = _CFXPCCreateValue(object);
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

xpc_object_t _CFXPCCreateValue(CFTypeRef object) {
    CFTypeID type = CFGetTypeID(object);
    xpc_object_t value = NULL;
    if (type == CFStringGetTypeID()) {
        char *text = _CFXPCCreateText(object);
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

CFTypeRef _CFXPCCreateObject(xpc_object_t value) {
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
            CFTypeRef object = _CFXPCCreateObject(one);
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
            CFTypeRef object = name ? _CFXPCCreateObject(one) : NULL;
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
