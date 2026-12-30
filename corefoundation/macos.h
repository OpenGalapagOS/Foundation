/* SPDX-License-Identifier: Apache-2.0 */
/* What the published CoreFoundation leaves to Apple's own headers when it is built for macOS. Every file of
 * it is compiled with this in front. */
#pragma once
#include <stdio.h>
#include <stdlib.h>
#include <sys/param.h>
/* After the others: it adds the functions with a locale to what was included before it. */
#include <xlocale.h>
#include <os/log.h>
#include <pthread.h>

typedef pthread_t _CFThreadRef;
typedef pthread_key_t _CFThreadSpecificKey;
/* A thread on macOS names itself alone, and CoreFoundation asks for no more. */
#define _CFThreadSetName(thread, name) pthread_setname_np(name)

#ifndef os_log_debug_enabled
#define os_log_debug_enabled(log) os_log_type_enabled(log, OS_LOG_TYPE_DEBUG)
#endif
#ifndef OS_LOG_SUBSYSTEM_RUNTIME_ISSUES
#define OS_LOG_SUBSYSTEM_RUNTIME_ISSUES "com.apple.runtime-issues"
#endif

#define __kCFAllocatorTypeID_CONST _kCFRuntimeIDCFAllocator
