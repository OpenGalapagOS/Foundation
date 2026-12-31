// SPDX-License-Identifier: Apache-2.0
// What the classes that read and write files have in common.
#import "common.h"
#include <errno.h>

// The error for the number that a call of the kernel left in `errno`, with the path or paths that it was about.
__attribute__((visibility("hidden"))) NSError *_NSFileError(int number, BOOL reads, NSString *path);
__attribute__((visibility("hidden"))) NSError *_NSFileErrorBetween(int number, NSString *path, NSString *other);
// The path of a URL. Leaves an error where the URL is not of a file.
__attribute__((visibility("hidden"))) NSString *_NSFilePath(NSURL *url, BOOL reads, NSError **error);

// A file as it is, with one reference for the caller, or nothing and an error.
__attribute__((visibility("hidden"))) NSData *_NSFileRead(NSString *path, NSDataReadingOptions options,
                                                          NSError **error);
__attribute__((visibility("hidden"))) BOOL _NSFileWrite(NSString *path, NSData *data, NSDataWritingOptions options,
                                                        NSError **error);

#define FAIL(error, made) \
    do { \
        if (error) *(error) = (made); \
        return 0; \
    } while (0)
