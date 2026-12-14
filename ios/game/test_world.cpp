#include "XyoWorldData.h"
#include <cassert>
#include <cstdio>
#include <limits>

static void emit(void *ptr,const char *key,const double *data,size_t count) {
    auto *fields=static_cast<int *>(ptr);
    if ((*fields)++>0) std::printf(",");
    std::printf("\"%s\":",key);
    if (count==1) std::printf("%.17g",data[0]);
    else std::printf("[%.17g,%.17g]",data[0],data[1]);
}

static void testInstances() {
    // Two padded records, with non-consecutive attributes in 3, 1, 2 order.
    const XyoInstanceLayout layout={80,{20,52,0}};
    unsigned char stream[160]={};
    const float rows[3][4]={{0,-2,0,30},{3,0,0,-20},{0,0,4,2}};
    for (int r=0;r<3;++r) memcpy(stream+80+layout.rows[r],rows[r],sizeof(rows[r]));
    float model[16];
    assert(XyoInstanceModel(&layout,stream,148,1,model));
    const float point[4]={3,2,-4,1};
    const float target[4]={26,-11,-14,1};
    for (int r=0;r<4;++r) {
        float result=0;
        for (int c=0;c<4;++c) result+=point[c]*model[4*c+r];
        assert(result==target[r]);
    }
    float saved[16];
    memcpy(saved,model,sizeof(saved));
    assert(!XyoInstanceModel(&layout,stream,147,1,model));
    assert(!XyoInstanceModel(&layout,stream,sizeof(stream),2,model));
    assert(!XyoInstanceModel(&layout,stream,sizeof(stream),SIZE_MAX,model));
    auto bad=layout;
    bad.rows[1]=24;
    assert(!XyoInstanceModel(&bad,stream,sizeof(stream),1,model));
    bad.rows[1]=SIZE_MAX;
    assert(!XyoInstanceModel(&bad,stream,sizeof(stream),1,model));
    float invalid=std::numeric_limits<float>::infinity();
    memcpy(stream+80,&invalid,sizeof(invalid));
    assert(!XyoInstanceModel(&layout,stream,sizeof(stream),1,model));
    assert(memcmp(saved,model,sizeof(model))==0);
}

int main() {
    testInstances();
    unsigned char raw[XyoClassicConstantsSize];
    assert(std::fread(raw,1,sizeof(raw),stdin)==sizeof(raw));
    XyoWorldState input={0,30000,30,1.0/60,.125,160,1,15,0,0,0,3};
    int fields=0;
    auto invalid=[&](XyoWorldState value){
        assert(!XyoWorldToShader(&value,raw,sizeof(raw),emit,&fields) && fields==0);
    };
    assert(!XyoWorldToShader(&input,raw,991,emit,&fields));
    auto broken=input;
    broken.clipNear=broken.clipFar; invalid(broken);
    broken=input; broken.skyLight=16; invalid(broken);
    broken=input; broken.rain=std::numeric_limits<double>::quiet_NaN(); invalid(broken);
    broken=input; broken.dimension=2; invalid(broken);
    broken=input; broken.eyeMedium=-1; invalid(broken);
    float invalidCamera=std::numeric_limits<float>::infinity();
    unsigned char copy[sizeof(raw)];
    memcpy(copy,raw,sizeof(copy));
    memcpy(copy,&invalidCamera,sizeof(float));
    assert(!XyoWorldToShader(&input,copy,sizeof(copy),emit,&fields));
    memset(copy,0,sizeof(copy));
    assert(!XyoWorldToShader(&input,copy,sizeof(copy),emit,&fields));
    assert(fields==0);
    for (int number=0;number<2;++number) {
        if (number) {
            input.eyeMedium=1;
            input.timeOfDayTicks=42000;
            input.frame++;
            input.blockLight=4.5;
            input.skyLight=3;
            input.rain=.75;
            input.wetness=.5;
        }
        for (int dim=-1;dim<=1;++dim) {
            input.dimension=dim;
            fields=0;
            std::printf("{\"dimension\":%d,\"values\":{",dim);
            assert(XyoWorldToShader(&input,raw,sizeof(raw),emit,&fields));
            assert(fields==10);
            std::puts("}}");
        }
    }
    return 0;
}
