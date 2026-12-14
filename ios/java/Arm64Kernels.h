#ifndef XYO_ARM64_KERNELS_H
#define XYO_ARM64_KERNELS_H
#include <math.h>
#include <stdint.h>

// Keep Java's evaluation order even on targets that fuse multiply-add by default.
#if defined(__clang__)
#pragma clang fp contract(off)
#endif

#include "KernelMath.inc"

// A shared face is not an intersection. Preserve strict comparisons and NaNs.
static inline int XyoOverlap(double x0,double y0,double z0,double x1,double y1,double z1,
                             double u0,double v0,double w0,double u1,double v1,double w1) {
    return (x0<u1 && x1>u0 && y0<v1 && y1>v0 && z0<w1 && z1>w0);
}

// Arithmetic wraps at 64 bits, including subtraction on either side of each range.
static inline uint64_t XyoClimate(const int64_t *lo,const int64_t *hi,const int64_t *point) {
    uint64_t sum=0;
    for(unsigned k=0;k<7;k++){
        uint64_t above=(uint64_t)point[k]-(uint64_t)hi[k];
        uint64_t below=(uint64_t)lo[k]-(uint64_t)point[k];
        uint64_t d=(int64_t)above>0?above:((int64_t)below>0?below:0);
        sum+=d*d;
    }
    return sum;
}

static inline double XyoGradient(unsigned h,double x,double y,double z) {
    // Standard improved Perlin basis, in the order used by this client.
    static const int8_t basis[16][3]={
        {1,1,0},{-1,1,0},{1,-1,0},{-1,-1,0},
        {1,0,1},{-1,0,1},{1,0,-1},{-1,0,-1},
        {0,1,1},{0,-1,1},{0,1,-1},{0,-1,-1},
        {1,1,0},{0,-1,1},{-1,1,0},{0,-1,-1}
    };
    const int8_t *d=basis[h&15];
    return d[0]*x+d[1]*y+d[2]*z;
}

// Equivalent to Java's narrowing double -> int then subtract-one floor.
static inline int32_t XyoFloor(double x) {
    if(isnan(x))return 0;
    if(x>=2147483647.0)return INT32_MAX;
    if(x< -2147483648.0)return INT32_MAX;
    int32_t i=(int32_t)x;
    return i-(x<(double)i);
}

// One transition per 3D sample. The eight corners share a single permutation table.
static inline double XyoNoise(const uint8_t *table,double x,double y,double z,double scale,double limit) {
    int32_t ix=XyoFloor(x),iy=XyoFloor(y),iz=XyoFloor(z);
    x-=ix; y-=iy; z-=iz;
    double v=XyoFade(y);
    if(scale!=0.0){
        double height=(limit>=0.0 && limit<y)?limit:y;
        y-=(double)XyoFloor(height/scale+(double)1.0e-7f)*scale;
    }
    double u=XyoFade(x),w=XyoFade(z),sides[2];
    unsigned x0=table[(uint32_t)ix&255u]+(uint32_t)iy;
    unsigned x1=table[((uint32_t)ix+1)&255u]+(uint32_t)iy;
    for(unsigned k=0;k<2;k++){
        double row[2];
        for(unsigned j=0;j<2;j++){
            unsigned z0=table[(x0+j)&255u]+(uint32_t)iz+k;
            unsigned z1=table[(x1+j)&255u]+(uint32_t)iz+k;
            double left=XyoGradient(table[z0&255u],x,y-j,z-k);
            double right=XyoGradient(table[z1&255u],x-1.0,y-j,z-k);
            row[j]=XyoMix(u,left,right);
        }
        sides[k]=XyoMix(v,row[0],row[1]);
    }
    return XyoMix(w,sides[0],sides[1]);
}
#endif
