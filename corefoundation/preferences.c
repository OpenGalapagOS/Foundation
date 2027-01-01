// SPDX-License-Identifier: Apache-2.0
// The settings of a program where cfprefsd keeps them. CFPreferences has what is above: the domains of an app, and
// which of them counts. Without the service it reads and writes the files itself, as before.
#include "ForFoundationOnly.h"
#include "xpc_values.h"
#include <CoreFoundation/CoreFoundation.h>
#include <math.h>
#include <os/lock.h>
#include <stdlib.h>
#include <sys/param.h>
#include <xpc/settings.h>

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
    char *name = _CFXPCCreateText(key);
    xpc_object_t value = name ? xpc_settings_copy_value(domain, name) : NULL;
    CFTypeRef object = value ? _CFXPCCreateObject(value) : NULL;
    if (value) xpc_release(value);
    free(name);
    return object;
}

static void set_value(CFTypeRef url, void *domain, CFStringRef key, CFTypeRef object) {
    char *name = _CFXPCCreateText(key);
    xpc_object_t value = object ? _CFXPCCreateValue(object) : NULL;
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
    CFDictionaryRef objects = _CFXPCCreateObject(all);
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
