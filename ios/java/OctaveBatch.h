#ifndef XYO_OCTAVE_BATCH_H
#define XYO_OCTAVE_BATCH_H

#include <jni.h>
#include <stddef.h>
#include <string.h>
#include "Arm64Kernels.h"

// Packed data lives in the Java heap and is never persisted. Null layers
// still consume a frequency step. Never assume byte[] is double-aligned.
typedef struct {
    double x,y,z,amplitude;
    uint64_t active;
} XyoLayerHeader;
typedef struct {
    XyoLayerHeader origin;
    uint8_t permutation[256];
} XyoLayer;

static jbyteArray invalidLayers(JNIEnv *env) {
    jclass ex=(*env)->FindClass(env,"java/lang/IllegalArgumentException");
    if(ex)(*env)->ThrowNew(env,ex,"Invalid vanilla octave data");
    return NULL;
}

static jbyteArray JNICALL packLayers(JNIEnv *env,jclass cls,jobjectArray layers,jobject amplitudes) {
    (void)cls;
    if(!layers || !amplitudes)return invalidLayers(env);
    jsize count=(*env)->GetArrayLength(env,layers);
    if((size_t)count>INT32_MAX/sizeof(XyoLayer))return invalidLayers(env);
    jclass type=(*env)->FindClass(env,"eof");
    if(!type)return NULL;
    jfieldID ox=(*env)->GetFieldID(env,type,"a","D");
    if(!ox)return NULL;
    jfieldID oy=(*env)->GetFieldID(env,type,"b","D");
    if(!oy)return NULL;
    jfieldID oz=(*env)->GetFieldID(env,type,"c","D");
    if(!oz)return NULL;
    jfieldID table=(*env)->GetFieldID(env,type,"e","[B");
    if(!table)return NULL;
    jclass list=(*env)->GetObjectClass(env,amplitudes);
    if(!list)return NULL;
    jmethodID get=(*env)->GetMethodID(env,list,"getDouble","(I)D");
    if(!get)return NULL;
    jbyteArray data=(*env)->NewByteArray(env,(jsize)(count*sizeof(XyoLayer)));
    if(!data)return NULL;
    for(jsize i=0;i<count;i++) {
        jobject layer=(*env)->GetObjectArrayElement(env,layers,i);
        if((*env)->ExceptionCheck(env))return NULL;
        if(!layer)continue; // Java zero-initializes the inactive record.
        if(!(*env)->IsInstanceOf(env,layer,type))return invalidLayers(env);
        XyoLayer value={0};
        value.origin.active=1;
        value.origin.x=(*env)->GetDoubleField(env,layer,ox);
        value.origin.y=(*env)->GetDoubleField(env,layer,oy);
        value.origin.z=(*env)->GetDoubleField(env,layer,oz);
        value.origin.amplitude=(*env)->CallDoubleMethod(env,amplitudes,get,i);
        if((*env)->ExceptionCheck(env))return NULL;
        jbyteArray p=(jbyteArray)(*env)->GetObjectField(env,layer,table);
        if((*env)->ExceptionCheck(env))return NULL;
        if(!p || (*env)->GetArrayLength(env,p)!=256)return invalidLayers(env);
        (*env)->GetByteArrayRegion(env,p,0,256,(jbyte *)value.permutation);
        if((*env)->ExceptionCheck(env))return NULL;
        (*env)->SetByteArrayRegion(env,data,(jsize)(i*sizeof(value)),sizeof(value),(const jbyte *)&value);
        if((*env)->ExceptionCheck(env))return NULL;
        (*env)->DeleteLocalRef(env,p);
        (*env)->DeleteLocalRef(env,layer);
    }
    return data;
}

static inline double XyoWrap(double x) {
    double v=x/33554432.0+0.5;
    // Java floors via a narrowing long conversion followed by subtraction.
    // Below Long.MIN_VALUE that subtraction wraps to Long.MAX_VALUE.
    double cell=isnan(v)?0.0:(v>=0x1p63 || v< -0x1p63)?0x1p63:floor(v);
    return x-cell*33554432.0;
}

static jdouble JNICALL sampleLayers(JNIEnv *env,jclass cls,jbyteArray data,jdouble frequency,
        jdouble weight,jdouble x,jdouble y,jdouble z,jdouble scale,jdouble limit,jboolean flat) {
    (void)cls;
    if(!data){invalidLayers(env);return 0;}
    jsize len=(*env)->GetArrayLength(env,data);
    if(len%sizeof(XyoLayer)){invalidLayers(env);return 0;}
    double sum=0.0;
    // Only perform pure arithmetic while the VM may be pinning the array.
    // Bound each critical section even for unusually deep octave lists.
    for(size_t start=0;start<(size_t)len;start+=64*sizeof(XyoLayer)) {
        uint8_t *bytes=(*env)->GetPrimitiveArrayCritical(env,data,NULL);
        if(!bytes)return 0;
        for(size_t j=start;j<(size_t)len && j<start+64*sizeof(XyoLayer);j+=sizeof(XyoLayer)) {
            XyoLayerHeader h;
            memcpy(&h,bytes+j,sizeof(h));
            if(h.active) {
                double ax=XyoWrap(x*frequency)+h.x;
                double ay=(flat?-h.y:XyoWrap(y*frequency))+h.y;
                double az=XyoWrap(z*frequency)+h.z;
                double value=XyoNoise(bytes+j+offsetof(XyoLayer,permutation),ax,ay,az,
                                      scale*frequency,limit*frequency);
                sum+=(h.amplitude*value)*weight;
            }
            frequency*=2.0;
            weight/=2.0;
        }
        (*env)->ReleasePrimitiveArrayCritical(env,data,bytes,JNI_ABORT);
    }
    static atomic_bool recorded;
    if(measure && !atomic_load_explicit(&recorded,memory_order_relaxed) &&
       !atomic_exchange_explicit(&recorded,1,memory_order_relaxed))Note("Perlin batch active");
    return sum;
}
#endif
