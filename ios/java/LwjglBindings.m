#import <Foundation/Foundation.h>
#include <jni.h>
#include <dlfcn.h>
#include <string.h>

typedef struct {const char *lib,*className,*method,*signature,*symbol,*overload;} XyoBinding;
static const XyoBinding iosBindings[]={
#include "bindings.inc"
};

// Each class is looked up without triggering its static initializer. All names
// and descriptors come from the iOS build inputs, never from instance folders.
static jint RegisterIOS(JNIEnv *env,jclass entry) {
    jclass classType=(*env)->FindClass(env,"java/lang/Class");
    jclass loaderType=(*env)->FindClass(env,"java/lang/ClassLoader");
    jmethodID forName=(*env)->GetStaticMethodID(env,classType,"forName","(Ljava/lang/String;ZLjava/lang/ClassLoader;)Ljava/lang/Class;");
    jmethodID getLoader=(*env)->GetStaticMethodID(env,loaderType,"getSystemClassLoader","()Ljava/lang/ClassLoader;");
    if(!forName || !getLoader)return -1;
    jobject loader=(*env)->CallStaticObjectMethod(env,loaderType,getLoader);
    if(!loader || (*env)->ExceptionCheck(env))return -1;
    size_t count=sizeof(iosBindings)/sizeof(iosBindings[0]);
    jint bound=0;
    const char *previous=NULL;
    void *handle=NULL;
    for(size_t i=0;i<count;){
        XyoBinding first=iosBindings[i];
        size_t end=i+1;
        while(end<count && !strcmp(first.className,iosBindings[end].className))end++;
        if(!previous || strcmp(previous,first.lib)){
            NSString *path=[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@(first.lib)];
            handle=dlopen(path.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
            if(!handle){
                jclass err=(*env)->FindClass(env,"java/lang/UnsatisfiedLinkError");
                if(err)(*env)->ThrowNew(env,err,first.lib);
                return -1;
            }
            // Java's static mobile loader cannot manage these iOS dylibs. dlopen
            // and RegisterNatives alone do not run the VM lifecycle callback.
            // LWJGL needs the JavaVM and thread-local storage for input events.
            if(!strcmp(first.lib,"liblwjgl.dylib")){
                JavaVM *vm=NULL;
                jint (*onLoad)(JavaVM *,void *)=(void *)dlsym(handle,"JNI_OnLoad");
                if(!onLoad || (*env)->GetJavaVM(env,&vm)!=JNI_OK || !vm ||
                   onLoad(vm,NULL)<JNI_VERSION_1_6 || (*env)->ExceptionCheck(env))return -1;
            }
            previous=first.lib;
        }
        JNINativeMethod *list=calloc(end-i,sizeof(JNINativeMethod));
        if(!list)return -1;
        int n=0;
        for(size_t j=i;j<end;j++){
            XyoBinding b=iosBindings[j];
            void *symbol=dlsym(handle,b.symbol);
            if(!symbol)symbol=dlsym(handle,b.overload);
            if(symbol)list[n++]=(JNINativeMethod){(char *)b.method,(char *)b.signature,symbol};
        }
        if(n){
            jstring name=(*env)->NewStringUTF(env,first.className);
            jclass cls=(jclass)(*env)->CallStaticObjectMethod(env,classType,forName,name,JNI_FALSE,loader);
            (*env)->DeleteLocalRef(env,name);
            if(!cls || (*env)->ExceptionCheck(env)){free(list);return -1;}
            int result=(*env)->RegisterNatives(env,cls,list,n);
            (*env)->DeleteLocalRef(env,cls);
            if(result!=JNI_OK || (*env)->ExceptionCheck(env)){free(list);return -1;}
            bound+=n;
        }
        free(list);i=end;
    }
    return bound;
}

static jstring CheckWindow(JNIEnv *env,jclass entry){
    NSString *path=[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"libglfw.dylib"];
    void *lib=dlopen(path.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
    const char *(*test)(void)=lib?(const char *(*)(void))dlsym(lib,"XyoCheckContext"):NULL;
    const char *text=test?test():"[XYO-G405] Missing GLFW backend";
    return (*env)->NewStringUTF(env,text);
}
#import <ImageIO/ImageIO.h>
static jbyteArray IconPng(JNIEnv *env,jclass cls,jbyteArray bytes){
    if(!bytes)return NULL;
    @autoreleasepool{
        jsize n=(*env)->GetArrayLength(env,bytes);
        if(n<33 || n>1048576)return NULL;
        NSMutableData *raw=[NSMutableData dataWithLength:n];
        (*env)->GetByteArrayRegion(env,bytes,0,n,raw.mutableBytes);
        if((*env)->ExceptionCheck(env) || memcmp(raw.bytes,"\211PNG\r\n\032\n",8))return NULL;
        CGImageSourceRef src=CGImageSourceCreateWithData((__bridge CFDataRef)raw,NULL);
        if(!src)return NULL;
        NSDictionary *info=CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src,0,NULL));
        CGImageRef icon=NULL;
        if([info[(__bridge NSString *)kCGImagePropertyPixelWidth] intValue]==64 &&
           [info[(__bridge NSString *)kCGImagePropertyPixelHeight] intValue]==64 &&
           CGImageSourceGetCount(src)==1 && CGImageSourceGetStatus(src)==kCGImageStatusComplete)
            icon=CGImageSourceCreateImageAtIndex(src,0,NULL);
        CFRelease(src);
        if(!icon)return NULL;
        NSMutableData *png=[NSMutableData data];
        CGImageDestinationRef dst=CGImageDestinationCreateWithData((__bridge CFMutableDataRef)png,CFSTR("public.png"),1,NULL);
        BOOL success=NO;
        if(dst){
            CGImageDestinationAddImage(dst,icon,NULL);
            success=CGImageDestinationFinalize(dst);CFRelease(dst);
        }
        CGImageRelease(icon);
        if(!success || !png.length || png.length>1048576)return NULL;
        jbyteArray result=(*env)->NewByteArray(env,(jsize)png.length);
        if(result)(*env)->SetByteArrayRegion(env,result,0,(jsize)png.length,png.bytes);
        return result;
    }
}
BOOL XyoLinkGraphics(JNIEnv *env,jclass entry,BOOL iconSupport) {
    if(iconSupport){
        jclass icon=(*env)->FindClass(env,"javax/imageio/ImageIO");
        JNINativeMethod image={"iconPng","([B)[B",(void *)IconPng};
        if(!icon || (*env)->RegisterNatives(env,icon,&image,1)!=JNI_OK)return NO;
        (*env)->DeleteLocalRef(env,icon);
    }
    JNINativeMethod binding={"registerGraphics","()I",(void *)RegisterIOS};
    JNINativeMethod check={"checkWindow","()Ljava/lang/String;",(void *)CheckWindow};
    return (*env)->RegisterNatives(env,entry,&binding,1)==JNI_OK && (*env)->RegisterNatives(env,entry,&check,1)==JNI_OK;
}
