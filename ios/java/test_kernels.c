#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "Arm64Kernels.h"

static uint64_t value(FILE *f,int n){
    uint64_t result=0;
    while(n--){
        int c=fgetc(f);
        if(c==EOF)exit(2);
        result=(result<<8)|(unsigned)c;
    }
    return result;
}
static double number(FILE *f){
    double d;
    uint64_t v=value(f,8);
    memcpy(&d,&v,sizeof(d));
    return d;
}

int main(int argc,char **argv){
    FILE *f=argc==2?fopen(argv[1],"rb"):NULL;
    if(!f)return 2;
    int64_t lo[7]={-1,-1,-1,-1,-1,-1,-1},hi[7]={1,1,1,1,1,1,1};
    int64_t p0[7]={-3,0,1,-1,1,4,2};
    if(XyoClimate(lo,hi,p0)!=14 || XyoClimate(lo,hi,hi)!=0)return 3;
    if(!XyoOverlap(-1,0,1,2,4,3,0,1,2,3,3,4))return 4;
    if(XyoOverlap(-1,0,1,2,4,3,2,1,2,3,3,4))return 5;
    if(XyoOverlap(NAN,0,1,2,4,3,0,1,2,3,3,4))return 6;
    int mismatches=0;
    for(int i=0;i<10000;i++){
        uint8_t p[256];
        if(fread(p,1,256,f)!=256)return 2;
        uint64_t seed=value(f,8);
        int32_t a=(int32_t)value(f,4),b=(int32_t)value(f,4),c=(int32_t)value(f,4);
        double x=number(f),y=number(f),z=number(f),s=number(f),l=number(f);
        double expected=number(f),dist=number(f);
        double actual=XyoNoise(p,x,y,z,s,l);
        double d=XyoDistance(seed,a,b,c,x,y,z);
        if(memcmp(&actual,&expected,8)||memcmp(&d,&dist,8)){
            if(mismatches++<4)fprintf(stderr,"case %d noise %a / %a dist %a / %a\n",i,actual,expected,d,dist);
        }
    }
    if(fgetc(f)!=EOF)return 2;
    fclose(f);
    printf("10000 noise and biome pairs, %d bit mismatches\n",mismatches);
    return mismatches!=0;
}
