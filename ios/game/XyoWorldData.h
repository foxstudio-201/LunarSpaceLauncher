#pragma once
#include <stddef.h>
#include <stdint.h>
#include <math.h>
#include <string.h>

// Neutral inputs at the point the game records a classic RenderChunk draw.
// Dimensions use the pack conventions, not an engine-specific enum.
typedef struct {
    int32_t dimension;                 // Nether -1, Overworld 0, End 1
    uint64_t timeOfDayTicks;
    uint32_t frame;
    double deltaSeconds;
    double clipNear, clipFar;
    double blockLight, skyLight;       // Smoothed light levels, 0..15
    int32_t eyeMedium;                 // Air 0, water 1, lava 2, powder snow 3
    double rain, wetness;
    int32_t moonPhase;
} XyoWorldState;

enum { XyoClassicConstantsSize = 992, XyoClassicModelOffset = 320 };
typedef struct {
    size_t stride;
    size_t rows[3]; // Three Float4 attributes in a CPU-readable instance stream.
} XyoInstanceLayout;

// Reproduce the three affine rows of the ordinary RenderChunk vertex program.
// 'stream' begins at the bound byte offset. All buffer ownership stays with the caller.
static inline int XyoInstanceModel(const XyoInstanceLayout *layout, const void *stream,
                                   size_t length, size_t index, float model[16]) {
    if (!layout || !stream || !model || layout->stride < 12*sizeof(float) ||
        index > length/layout->stride) return 0;
    const size_t start=index*layout->stride;
    const size_t width=4*sizeof(float);
    if (length-start < width) return 0;
    float next[16]={0};
    for (size_t r=0;r<3;++r) {
        const size_t offset=layout->rows[r];
        if (offset>layout->stride-width || offset>length-start-width) return 0;
        for (size_t k=0;k<r;++k) {
            const size_t prev=layout->rows[k];
            if (prev<offset+width && offset<prev+width) return 0;
        }
        float row[4];
        memcpy(row,(const unsigned char *)stream+start+offset,width);
        for (size_t c=0;c<4;++c) {
            if (!isfinite(row[c])) return 0;
            next[c*4+r]=row[c];
        }
    }
    next[15]=1;
    memcpy(model,next,sizeof(next));
    return 1;
}
typedef void (*XyoWorldValue)(void *context, const char *name, const double *values, size_t count);

// The game retains ownership of both inputs. No output is sent on invalid input.
static inline int XyoWorldToShader(const XyoWorldState *s, const void *constants, size_t size,
                                   XyoWorldValue write, void *context) {
    if (!s || !constants || size != XyoClassicConstantsSize || !write ||
        s->dimension < -1 || s->dimension > 1 || !isfinite(s->deltaSeconds) || s->deltaSeconds < 0 ||
        !(s->clipNear > 0 && s->clipFar > s->clipNear && isfinite(s->clipFar)) ||
        !(s->blockLight >= 0 && s->blockLight <= 15 && s->skyLight >= 0 && s->skyLight <= 15) ||
        s->eyeMedium < 0 || s->eyeMedium > 3 || s->moonPhase < 0 || s->moonPhase > 7 ||
        !(s->rain >= 0 && s->rain <= 1 && s->wetness >= 0 && s->wetness <= 1)) return 0;
    const unsigned char *bytes = (const unsigned char *)constants;
    const size_t starts[] = {0, 48, 128, 144, 304, 784};
    const size_t counts[] = {4, 16, 4, 4, 4, 16};
    for (size_t i=0; i<sizeof(starts)/sizeof(starts[0]); ++i) {
        for (size_t j=0; j<counts[i]; ++j) {
            float v;
            memcpy(&v, bytes+starts[i]+j*sizeof(float), sizeof(float));
            if (!isfinite(v) || (starts[i]==304 && j>=2 && (v<1 || v>16384))) return 0;
        }
    }
    const double light[] = {round(s->blockLight*16), round(s->skyLight*16)};
    const double medium=s->eyeMedium, moon=s->moonPhase;
    const double ticks=(double)(s->timeOfDayTicks%24000), frame=s->frame;
    write(context,"worldTime",&ticks,1);
    write(context,"frameCounter",&frame,1);
    write(context,"frameTime",&s->deltaSeconds,1);
    write(context,"near",&s->clipNear,1);
    write(context,"far",&s->clipFar,1);
    write(context,"eyeBrightnessSmooth",light,2);
    write(context,"isEyeInWater",&medium,1);
    write(context,"rainStrength",&s->rain,1);
    write(context,"wetness",&s->wetness,1);
    write(context,"moonPhase",&moon,1);
    return 1;
}
