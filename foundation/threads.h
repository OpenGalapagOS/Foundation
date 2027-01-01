// SPDX-License-Identifier: Apache-2.0
// What the files about threads and run loops have in common.
#pragma once
#import "common.h"
#include <objc/message.h>

// Sends a message with one argument or none to whom the message means nothing more than that.
#define SEND(target, message, argument) ((void (*)(id, SEL, id))objc_msgSend)(target, message, argument)

// The class of service as pthread(3) has it. The default of Foundation is not one of these.
__attribute__((visibility("hidden"))) qos_class_t _NSClassOfService(NSQualityOfService service);

// A mode for CoreFoundation, which knows the common modes by the place of their name.
static inline CFStringRef _NSMode(NSString *mode) {
    return [mode isEqual:(id)kCFRunLoopCommonModes] ? kCFRunLoopCommonModes : (CFStringRef)mode;
}
