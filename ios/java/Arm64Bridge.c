// Narrow JVMTI load-time adapters for math in Xyo's own JVM. No code generation,
// executable memory, external process, or modification to downloaded files.
#include <jni.h>
#include <jvmti.h>
#ifndef XYO_HOST_TEST
#include <CommonCrypto/CommonDigest.h>
#endif
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include "Arm64Kernels.h"

typedef struct {
    const char *name;
    jint size,cpEnd,base,start,end,extraSize,bodySize;
    unsigned char sha[32],extra[160],body[112];
} Adapter;
static const Adapter adapters[]={
#include "AOTPlan.inc"
};
static _Atomic uint64_t noiseCount;
static int measure,useOctaves;
static jobject systemLoader;

static void Note(const char *event) {
    FILE *log=fopen("logs/java-console.log","a");
    if(log){fprintf(log,"[Xyo] AOT %s\n",event);fclose(log);}
}

static void JNICALL adapt(jvmtiEnv *ti,JNIEnv *env,jclass redef,jobject loader,const char *name,
                          jobject domain,jint length,const unsigned char *input,
                          jint *newLength,unsigned char **newData) {
    (void)domain;
    if(!name || !loader || redef || (!useOctaves && !strcmp(name,"eoi")))return;
    for(size_t i=0;i<sizeof(adapters)/sizeof(adapters[0]);++i){
        const Adapter *a=adapters+i;
        if(length!=a->size || strcmp(name,a->name) ||
           !(*env)->IsSameObject(env,loader,systemLoader))continue;
        unsigned char digest[CC_SHA256_DIGEST_LENGTH];
        CC_SHA256(input,(CC_LONG)length,digest);
        if(memcmp(digest,a->sha,sizeof(digest)))return;
        jint n=length+a->extraSize+a->bodySize-(a->end-a->start);
        unsigned char *out=NULL;
        if((*ti)->Allocate(ti,n,&out)!=JVMTI_ERROR_NONE || !out)return;
        memcpy(out,input,a->cpEnd);
        if(a->extraSize){
            out[8]=(unsigned char)((a->base+6)>>8);
            out[9]=(unsigned char)(a->base+6);
        }
        memcpy(out+a->cpEnd,a->extra,a->extraSize);
        memcpy(out+a->cpEnd+a->extraSize,input+a->cpEnd,a->start-a->cpEnd);
        memcpy(out+a->start+a->extraSize,a->body,a->bodySize);
        memcpy(out+a->start+a->extraSize+a->bodySize,input+a->end,length-a->end);
        *newLength=n;
        *newData=out;
        Note(a->name);
        return;
    }
}

static jdouble JNICALL noise(JNIEnv *env,jclass cls,jbyteArray p,jdouble x,jdouble y,jdouble z,
                             jdouble scale,jdouble limit) {
    (void)cls;
    if(!p || (*env)->GetArrayLength(env,p)!=256){
        jclass ex=(*env)->FindClass(env,"java/lang/IllegalArgumentException");
        if(ex)(*env)->ThrowNew(env,ex,"Expected 256 permutation entries");
        return 0;
    }
    uint8_t table[256];
    (*env)->GetByteArrayRegion(env,p,0,256,(jbyte *)table);
    if((*env)->ExceptionCheck(env))return 0;
    if(measure){
        uint64_t n=atomic_fetch_add_explicit(&noiseCount,1,memory_order_relaxed)+1;
        if(n==1 || (n>=1048576 && !(n&(n-1)))){
            char message[80];
            snprintf(message,sizeof(message),"noise=%llu",(unsigned long long)n);
            Note(message);
        }
    }
    return XyoNoise(table,x,y,z,scale,limit);
}

static jdouble JNICALL distance(JNIEnv *env,jclass cls,jlong seed,jint x,jint y,jint z,
                                jdouble dx,jdouble dy,jdouble dz) {
    (void)env;(void)cls;
    static atomic_bool recorded;
    if(measure && !atomic_load_explicit(&recorded,memory_order_relaxed) &&
       !atomic_exchange_explicit(&recorded,1,memory_order_relaxed))Note("biome active");
    return XyoDistance((uint64_t)seed,x,y,z,dx,dy,dz);
}

// Both callbacks are called by the atlas on the render thread. Keep per-thread
// method IDs so a call from a different thread cannot observe a partial lookup.
static void JNICALL advance(JNIEnv *env,jclass cls,jobject sprite,jint count) {
    (void)cls;
    static _Thread_local jclass spriteClass;
    static _Thread_local jmethodID tick;
    if(!tick){
        jclass type=(*env)->FindClass(env,"gql$a");
        if(!type)return;
        spriteClass=(*env)->NewGlobalRef(env,type);
        if(!spriteClass)return;
        tick=(*env)->GetMethodID(env,type,"a","()V");
        (*env)->DeleteLocalRef(env,type);
        if(!tick)return;
    }
    if(!sprite || count<1 || count>10 || !(*env)->IsInstanceOf(env,sprite,spriteClass))return;
    if(measure && count>1){
        static atomic_bool recorded;
        if(!atomic_load_explicit(&recorded,memory_order_relaxed) &&
           !atomic_exchange_explicit(&recorded,1,memory_order_relaxed))Note("sprite batch active");
    }
    for(int i=0;i<count;i++){
        (*env)->CallVoidMethod(env,sprite,tick);
        if((*env)->ExceptionCheck(env))break;
    }
}

static void JNICALL emit(JNIEnv *env,jclass cls,jobject texture,jint x,jint y,jint frame) {
    (void)cls;
    static _Thread_local jclass textureClass;
    static _Thread_local jmethodID upload;
    if(!upload){
        jclass type=(*env)->FindClass(env,"gqf$a");
        if(!type)return;
        textureClass=(*env)->NewGlobalRef(env,type);
        if(!textureClass)return;
        upload=(*env)->GetMethodID(env,type,"a","(III)V");
        (*env)->DeleteLocalRef(env,type);
        if(!upload)return;
    }
    if(texture && (*env)->IsInstanceOf(env,texture,textureClass))(*env)->CallVoidMethod(env,texture,upload,x,y,frame);
}

static jboolean JNICALL overlap(JNIEnv *env,jclass cls,jdouble x0,jdouble y0,jdouble z0,
                                jdouble x1,jdouble y1,jdouble z1,jdouble u0,jdouble v0,jdouble w0,
                                jdouble u1,jdouble v1,jdouble w1) {
    (void)env;(void)cls;
    static atomic_bool recorded;
    if(measure && !atomic_load_explicit(&recorded,memory_order_relaxed) &&
       !atomic_exchange_explicit(&recorded,1,memory_order_relaxed))Note("AABB active");
    return XyoOverlap(x0,y0,z0,x1,y1,z1,u0,v0,w0,u1,v1,w1)?JNI_TRUE:JNI_FALSE;
}

static jlong JNICALL climate(JNIEnv *env,jclass cls,jobjectArray ranges,jlongArray point) {
    (void)cls;
    static _Thread_local jclass rangeType;
    static _Thread_local jfieldID low,high;
    if(!rangeType){
        jclass type=(*env)->FindClass(env,"def$b");
        if(!type)return 0;
        low=(*env)->GetFieldID(env,type,"b","J");
        if(!low)return 0;
        high=(*env)->GetFieldID(env,type,"c","J");
        if(!high)return 0;
        rangeType=(*env)->NewGlobalRef(env,type);
        if(!rangeType)return 0;
    }
    if(!ranges || !point || (*env)->GetArrayLength(env,ranges)<7 || (*env)->GetArrayLength(env,point)<7)goto invalid;
    int64_t min[7],max[7],values[7];
    jlong coords[7];
    (*env)->GetLongArrayRegion(env,point,0,7,coords);
    if((*env)->ExceptionCheck(env))return 0;
    for(int k=0;k<7;k++){
        jobject item=(*env)->GetObjectArrayElement(env,ranges,k);
        if((*env)->ExceptionCheck(env))return 0;
        if(!item || !(*env)->IsInstanceOf(env,item,rangeType))goto invalid;
        min[k]=(*env)->GetLongField(env,item,low);
        max[k]=(*env)->GetLongField(env,item,high);
        values[k]=coords[k];
        (*env)->DeleteLocalRef(env,item);
    }
    static atomic_bool recorded;
    if(measure && !atomic_load_explicit(&recorded,memory_order_relaxed) &&
       !atomic_exchange_explicit(&recorded,1,memory_order_relaxed))Note("climate active");
    return (jlong)XyoClimate(min,max,values);
invalid:;
    jclass ex=(*env)->FindClass(env,"java/lang/IllegalArgumentException");
    if(ex)(*env)->ThrowNew(env,ex,"Expected seven climate ranges");
    return 0;
}

#include "OctaveBatch.h"

static int linkMath(JavaVM *vm,JNIEnv *env) {
    jvmtiEnv *ti=NULL;
    if((*vm)->GetEnv(vm,(void **)&ti,JVMTI_VERSION_1_2)!=JNI_OK || !ti)return 0;
    jclass math=(*env)->FindClass(env,"studio/xyo/launcher/Arm64Math");
    JNINativeMethod methods[]={
        {"advance","(Ljava/lang/Object;I)V",(void *)advance},
        {"emit","(Ljava/lang/Object;III)V",(void *)emit},
        {"overlap","(DDDDDDDDDDDD)Z",(void *)overlap},
        {"climate","([Ljava/lang/Object;[J)J",(void *)climate},
        {"packLayers","([Ljava/lang/Object;Ljava/lang/Object;)[B",(void *)packLayers},
        {"sampleLayers","([BDDDDDDDZ)D",(void *)sampleLayers},
        {"noise","([BDDDDD)D",(void *)noise},
        {"distance","(JIIIDDD)D",(void *)distance}
    };
    if(!math || (*env)->RegisterNatives(env,math,methods,sizeof(methods)/sizeof(methods[0])))return 0;
    jclass type=(*env)->FindClass(env,"java/lang/ClassLoader");
    jmethodID getLoader=type?(*env)->GetStaticMethodID(env,type,"getSystemClassLoader","()Ljava/lang/ClassLoader;"):NULL;
    jobject loader=getLoader?(*env)->CallStaticObjectMethod(env,type,getLoader):NULL;
    if(!loader || (*env)->ExceptionCheck(env))return 0;
    systemLoader=(*env)->NewGlobalRef(env,loader);
    if(!systemLoader)return 0;
    jvmtiEventCallbacks callbacks={0};
    callbacks.ClassFileLoadHook=adapt;
    if((*ti)->SetEventCallbacks(ti,&callbacks,sizeof(callbacks))!=JVMTI_ERROR_NONE)return 0;
    return (*ti)->SetEventNotificationMode(ti,JVMTI_ENABLE,JVMTI_EVENT_CLASS_FILE_LOAD_HOOK,NULL)==JVMTI_ERROR_NONE;
}

void XyoStartKernels(JavaVM *vm,JNIEnv *env,int metrics,int octaves) {
    useOctaves=octaves;
    measure=metrics;
    int enabled=linkMath(vm,env);
    if((*env)->ExceptionCheck(env))(*env)->ExceptionClear(env);
    Note(enabled?"ARM64 ready":"Java fallback");
}
