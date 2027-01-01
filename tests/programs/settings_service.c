// SPDX-License-Identifier: Apache-2.0
// CFPreferences where cfprefsd keeps the settings, with launchd and notifyd, all in this program.
#include <services.h>
#include <CoreFoundation/CoreFoundation.h>

#define main cfprefsd_main
#include "src/launchd/cfprefsd/files.c"
#include "src/launchd/cfprefsd/main.c"
#undef main

static void *run_cfprefsd(void *nothing) {
    cfprefsd_main();
    return NULL;
}

struct program programs[] = {{"/usr/sbin/notifyd", run_notifyd}, {"/usr/sbin/cfprefsd", run_cfprefsd}, {}};

static const CFStringRef APP = CFSTR("org.example.service");

static bool is(CFStringRef key, CFTypeRef wanted) {
    CFTypeRef value = CFPreferencesCopyAppValue(key, APP);
    bool same = value && wanted ? CFEqual(value, wanted) : value == wanted;
    if (value) CFRelease(value);
    return same;
}

static CFNumberRef number(int64_t value) { return CFNumberCreate(NULL, kCFNumberSInt64Type, &value); }

int bench_main(void) {
    static const char TEXT[] = {
#embed "src/launchd/cfprefsd/org.opengalapagos.cfprefsd.plist"
    };
    begin_launchd();
    load_notifyd();
    load(TEXT, sizeof(TEXT));

    // One of each kind, as it was set.
    unsigned char bytes[] = {0, 1, 255};
    uint64_t wide[] = {0, ~0ull};
    double real = 0.1;
    CFTypeRef kinds[] = {
        CFSTR("섬 😀"),
        number(-5),
        CFNumberCreate(NULL, 17, wide),
        CFNumberCreate(NULL, kCFNumberDoubleType, &real),
        kCFBooleanTrue,
        CFDataCreate(NULL, bytes, 3),
        CFDateCreate(NULL, 820000000.123456789),
        CFDateCreate(NULL, -1e9 - 0.3),
    };
    CFArrayRef list = CFArrayCreate(NULL, kinds, 8, &kCFTypeArrayCallBacks);
    CFDictionaryRef all = CFDictionaryCreate(NULL, (const void *[]){CFSTR("list")}, (const void *[]){list}, 1,
                                             &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFPreferencesSetAppValue(CFSTR("all"), all, APP);
    SAME(programs[1].starts, 1);
    CHECK(is(CFSTR("all"), all));
    CHECK(is(CFSTR("none"), NULL));
    CHECK(CFPreferencesAppSynchronize(APP));
    CHECK(is(CFSTR("all"), all));

    // The file has it, and says the same to who reads it without the service.
    char path[1024];
    extern CFURLRef home(void) __asm__("_CFCopyHomeDirectoryURL");
    CHECK(CFURLGetFileSystemRepresentation(home(), true, (UInt8 *)path, sizeof(path) - 60));
    strcat(path, "/Library/Preferences/org.example.service.plist");
    CFURLRef url = CFURLCreateFromFileSystemRepresentation(NULL, (UInt8 *)path, strlen(path), false);
    CFReadStreamRef stream = CFReadStreamCreateWithFile(NULL, url);
    CHECK(CFReadStreamOpen(stream));
    CFDictionaryRef file = CFPropertyListCreateWithStream(NULL, stream, 0, 0, NULL, NULL);
    CHECK(file && CFEqual(CFDictionaryGetValue(file, CFSTR("all")), all));

    // Another program sets something. This one sees it without asking for it.
    int error;
    xpc_object_t changes = xpc_dictionary_create_empty();
    xpc_dictionary_set_string(changes, "other", "there");
    SAME(settings_change(path, changes, false), 0);
    post(path);
    CHECK(comes(^{ return (int)is(CFSTR("other"), CFSTR("there")); }, 1));
    CHECK(is(CFSTR("all"), all));
    CFDictionaryRef both = CFPreferencesCopyMultiple(NULL, APP, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    SAME(CFDictionaryGetCount(both), 2);
    CFArrayRef keys = CFPreferencesCopyKeyList(APP, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    SAME(CFArrayGetCount(keys), 2);

    CFPreferencesSetAppValue(CFSTR("all"), NULL, APP);
    CHECK(is(CFSTR("all"), NULL) && is(CFSTR("other"), CFSTR("there")));
    CHECK(CFPreferencesAppSynchronize(APP));
    xpc_object_t left = settings_read(path, &error);
    SAME(xpc_dictionary_get_count(left), 1);
    SAME(programs[1].starts, 1);
    return 0;
}
