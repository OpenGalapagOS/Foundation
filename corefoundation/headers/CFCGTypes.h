// SPDX-License-Identifier: Apache-2.0
// The points, sizes and rectangles that CoreGraphics and Foundation share. CoreFoundation's published source has none.
#pragma once
#include <CoreFoundation/CFBase.h>
#include <float.h>

CF_ASSUME_NONNULL_BEGIN
CF_EXTERN_C_BEGIN

typedef double CGFloat;
// What CoreGraphics then does not declare again
#define CF_DEFINES_CG_TYPES 1
#define CF_DEFINES_CGAFFINETRANSFORM 1

#define CGFLOAT_DEFINED 1
#define CGFLOAT_TYPE double
#define CGFLOAT_IS_DOUBLE 1
#define CGFLOAT_MIN DBL_MIN
#define CGFLOAT_MAX DBL_MAX
#define CGFLOAT_EPSILON DBL_EPSILON

struct CGPoint {
    CGFloat x;
    CGFloat y;
};
typedef struct CGPoint CGPoint;
#define CG_BOXABLE __attribute__((objc_boxable))
struct CGSize {
    CGFloat width;
    CGFloat height;
};
typedef struct CGSize CGSize;
#define CGVECTOR_DEFINED 1
struct CGVector {
    CGFloat dx;
    CGFloat dy;
};
typedef struct CGVector CGVector;
struct CGRect {
    CGPoint origin;
    CGSize size;
};
typedef struct CGRect CGRect;

typedef CF_ENUM(uint32_t, CGRectEdge) { CGRectMinXEdge, CGRectMinYEdge, CGRectMaxXEdge, CGRectMaxYEdge };

typedef struct CGAffineTransform CGAffineTransform;
struct CGAffineTransform {
    CGFloat a, b, c, d;
    CGFloat tx, ty;
};

CF_EXTERN_C_END
CF_ASSUME_NONNULL_END
