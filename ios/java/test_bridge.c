// Host JVM integration probe. Not part of the iOS target.
#include <stddef.h>
#define XYO_HOST_TEST 1
extern unsigned char *SHA256(const unsigned char *,size_t,unsigned char *);
#define CC_SHA256 SHA256
#define CC_SHA256_DIGEST_LENGTH 32
typedef unsigned int CC_LONG;
#include "Arm64Bridge.c"

JNIEXPORT void JNICALL Java_probe_TestPerlin_install(JNIEnv *env,jclass cls,jboolean batch) {
    (void)cls;
    JavaVM *vm=NULL;
    if((*env)->GetJavaVM(env,&vm)==JNI_OK)XyoStartKernels(vm,env,1,batch);
}
