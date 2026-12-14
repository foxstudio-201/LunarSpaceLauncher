// JIMAGE 1.0, little-endian, uncompressed resources as used by the pinned mobile JREs.
// Keep the signed interpreter's java.base. Export the remaining class data as a
// deterministic, stored ZIP for -Xbootclasspath/a. No native code is extracted.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

typedef struct {unsigned char *p; size_t len,cap;} Buffer;
static int put(Buffer *b,const void *p,size_t n){
    if(n>b->cap-b->len)return 0;
    memcpy(b->p+b->len,p,n);b->len+=n;return 1;
}
static uint32_t word(const uint8_t *data,size_t off){
    uint32_t out;memcpy(&out,data+off,4);return out;
}
static const char *strAt(const uint8_t *str,size_t size,uint64_t idx){
    if(idx>=size||!memchr(str+idx,0,size-idx))return NULL;
    return (const char *)(str+idx);
}
#pragma pack(push,1)
typedef struct {
    uint16_t version,flag,method,time,date;
    uint32_t crc,compressed,size;
    uint16_t name,extra;
} Entry;
typedef struct {
    uint32_t magic;uint16_t creator;Entry entry;
    uint16_t comment,disk,internal;uint32_t attr,offset;
} Central;
typedef struct {
    uint32_t magic;uint16_t disk,start,here,total;
    uint32_t size,offset;uint16_t comment;
} End;
#pragma pack(pop)
size_t XyoClassZip(const uint8_t *data,size_t bytes,uint8_t *out,size_t capacity) {
    if(bytes<28 || word(data,0)!=0xcafedada || word(data,4)!=65536)return 0;
    size_t n=word(data,16),locSize=word(data,20),strings=word(data,24);
    size_t locOffset=28+8*n,content=locOffset+locSize+strings;
    if(n>100000 || content>bytes || capacity>UINT32_MAX)return 0;
    const uint8_t *loc=data+locOffset,*str=loc+locSize;
    Buffer dst={out,0,capacity},index={malloc(4*1024*1024),0,4*1024*1024};
    if(!index.p)return 0;
    size_t result=0;
    uint16_t count=0;
    for(size_t i=0;i<n;i++){
        size_t p=word(data,28+4*n+4*i);
        if(!p)continue;
        uint64_t a[8]={0};
        for(;;){
            if(p>=locSize)goto done;
            uint8_t tag=loc[p++];if(tag<8)break;
            int k=tag>>3,len=(tag&7)+1;
            if(k>=8 || p+len>locSize)goto done;
            for(int j=0;j<len;j++)a[k]=(a[k]<<8)|loc[p++];
        }
        const char *module=strAt(str,strings,a[1]),*path=strAt(str,strings,a[2]);
        const char *base=strAt(str,strings,a[3]),*ext=strAt(str,strings,a[4]);
        if(!module || !path || !base || !ext)goto done;
        if((strncmp(module,"java.",5)&&strncmp(module,"jdk.",4)) || !strcmp(module,"java.base")
           || !strcmp(base,"module-info") || !*base || !strcmp(ext,"dylib") || !strcmp(ext,"so"))continue;
        if(a[6] || a[5]>bytes-content || a[7]>bytes-content-a[5] || count==UINT16_MAX)goto done;
        char name[2048];int len=snprintf(name,sizeof name,"%s%s%s%s%s",path,*path?"/":"",base,*ext?".":"",ext);
        if(len<1 || len>=(int)sizeof name || name[0]=='/' || strstr(name,"../"))goto done;
        const uint8_t *file=data+content+a[5];uint32_t size=(uint32_t)a[7];
        const uint32_t magic=0x04034b50;
        Entry e={20,2048,0,0,33,(uint32_t)crc32(0,file,size),size,size,(uint16_t)len,0};
        Central c={0x02014b50,20,e,0,0,0,0,(uint32_t)dst.len};
        if(!put(&dst,&magic,4)||!put(&dst,&e,sizeof e)||!put(&dst,name,len)||!put(&dst,file,size)||
           !put(&index,&c,sizeof c)||!put(&index,name,len))goto done;
        count++;
    }
    End end={0x06054b50,0,0,count,count,(uint32_t)index.len,(uint32_t)dst.len,0};
    if(count && put(&dst,index.p,index.len) && put(&dst,&end,sizeof end))result=dst.len;
done:
    free(index.p);return result;
}
