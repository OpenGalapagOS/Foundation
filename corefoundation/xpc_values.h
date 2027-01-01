// SPDX-License-Identifier: Apache-2.0
// Objects of property lists as values of libxpc, for the services that get them, and back.
#pragma once
#include <CoreFoundation/CoreFoundation.h>
#include <xpc/xpc.h>

// As UTF-8, to be freed. NULL for what has no such form.
CF_PRIVATE char *_CFXPCCreateText(CFStringRef string);
// NULL for an object that a property list cannot have.
CF_PRIVATE xpc_object_t _CFXPCCreateValue(CFTypeRef object);
CF_PRIVATE CFTypeRef _CFXPCCreateObject(xpc_object_t value);
