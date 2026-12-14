#import "JavaVM.h"
extern XyoPlayMode XyoAccountMode(NSDictionary *);
#import "Performance.h"
#import <Security/Security.h>
#include <jni.h>
#include <dlfcn.h>
#include <sys/mman.h>
#include <unistd.h>

extern void loadfunctions(void);
extern BOOL XyoLinkGraphics(JNIEnv *,jclass,BOOL);
NSString *XyoJavaRoot(void){return [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"lib"];}
static NSString *Documents(void) {
    return [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject.path;
}

static NSDictionary *CurrentSession(NSDictionary *account) {
    if(!account[@"key"])return nil;
    NSDictionary *key=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:@"studio.xyo.launcher.sessions",(__bridge id)kSecAttrAccount:account[@"key"],
        (__bridge id)kSecReturnData:@YES,(__bridge id)kSecMatchLimit:(__bridge id)kSecMatchLimitOne};
    CFTypeRef raw=NULL;
    if(SecItemCopyMatching((__bridge CFDictionaryRef)key,&raw)!=errSecSuccess)return nil;
    NSData *data=CFBridgingRelease(raw);
    return [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
}

static jstring JavaText(JNIEnv *env,NSString *value){
    NSUInteger count=value.length;
    if(count>65535)return NULL;
    unichar *chars=calloc(count+1,sizeof(unichar));
    if(!chars)return NULL;
    [value getCharacters:chars range:NSMakeRange(0,count)];
    jstring result=(*env)->NewString(env,(const jchar *)chars,(jsize)count);
    free(chars);return result;
}
static NSString *Text(JNIEnv *env,jstring value) {
    if(!value)return nil;
    const jchar *chars=(*env)->GetStringChars(env,value,NULL);
    if(!chars)return nil;
    NSString *out=[NSString stringWithCharacters:chars length:(NSUInteger)(*env)->GetStringLength(env,value)];
    (*env)->ReleaseStringChars(env,value,chars);
    return out;
}
typedef jint (*CreateVM)(JavaVM **,void **,void *);

// Check the process's actual JIT capability, not just whether a debugger is connected.
// No instructions are written or executed in the test mapping.
static BOOL JITAvailable(void) {
#ifdef MAP_JIT
    size_t size=(size_t)getpagesize();
    void *page=mmap(NULL,size,PROT_READ|PROT_WRITE|PROT_EXEC,MAP_PRIVATE|MAP_ANON|MAP_JIT,-1,0);
    if(page==MAP_FAILED)return NO;
    munmap(page,size);
    return YES;
#else
    return NO;
#endif
}
static void RunNote(NSString *dir,const char *note) {
    NSString *path=[dir stringByAppendingPathComponent:@"logs/java-console.log"];
    FILE *out=fopen(path.fileSystemRepresentation,"a");
    if(out){fprintf(out,"[Xyo] %s\n",note);fclose(out);}
}

static NSString *RunVM(NSDictionary *plan,NSURL *resources,NSURL *instance,NSDictionary *account,XyoPlayMode mode,NSInteger ram){
    NSString *root=XyoJavaRoot(),*dir=instance.path?:Documents();
    BOOL demo=mode==XyoPlayTrial;
    BOOL online=mode==XyoPlayMicrosoft;
    BOOL offlineTest=mode==XyoPlayOffline && [account[@"type"] isEqual:@"offline"] &&
        [NSProcessInfo.processInfo.arguments containsObject:@"-XyoOfflineTest"];
    BOOL diagnostics=demo || offlineTest;
    if(plan && (mode==XyoPlayUnavailable || XyoAccountMode(account)!=mode))
        return @"[XYO-A409] Hồ sơ đã thay đổi. Hãy chọn lại tài khoản rồi nhấn Chơi.";
    if(plan && ![[NSUserDefaults.standardUserDefaults stringForKey:@"activePlayer"]?:@"" isEqual:account[@"key"]?:@""])
        return @"[XYO-A406] Hồ sơ đã đổi. Nhấn Chơi để dùng tài khoản mới.";
    NSString *token=@"0";
    if(plan && online){
        NSDictionary *session=CurrentSession(account);
        if(![session[@"accessToken"] length] || [session[@"expiresAt"] doubleValue]<=NSDate.date.timeIntervalSince1970+30)
            return @"[XYO-A401] Phiên Microsoft đã hết hạn. Vui lòng đăng nhập lại.";
        token=session[@"accessToken"];
    }
    if(plan && [plan[@"java"] integerValue]>27)return @"[XYO-J301] Phiên bản này yêu cầu Java mới hơn bộ chạy iOS.";
    if(plan && ![plan[@"main"] isEqual:@"net.minecraft.client.main.Main"])
        return @"[XYO-J302] Chưa hỗ trợ điểm khởi động của phiên bản này.";
    BOOL fastFrames=XyoFPSProfile() && [plan[@"version"] isEqual:@"1.21.1"];
    if([plan[@"version"] isEqual:@"1.21.1"]){
        NSError *problem=nil;
        if(!XyoTuneOptions(dir,fastFrames,&problem))
            return [@"[XYO-F106] Không lưu được cấu hình FPS. " stringByAppendingString:problem.localizedDescription?:@""];
    }
    static BOOL active=NO;
    @synchronized(NSProcessInfo.processInfo){
        if(active)return @"[XYO-J307] Hãy đóng hẳn Xyo rồi mở lại để tạo phiên Java mới.";
        active=YES;
    }
    NSMutableArray *cp=[NSMutableArray arrayWithObject:[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"xyo-entry.jar"]];
    BOOL mobileLWJGL=NO;
    for(NSString *file in plan[@"classPath"]){
        NSString *name=file.lastPathComponent;
        if([file hasPrefix:@"libraries/org/lwjgl/"] && [name hasSuffix:@"-3.3.3.jar"]){
            NSString *mobile=[name stringByReplacingOccurrencesOfString:@"-3.3.3.jar" withString:@".jar"];
            NSString *path=[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:[@"ios-java/" stringByAppendingString:mobile]];
            if([NSFileManager.defaultManager fileExistsAtPath:path]){
                if([mobile isEqual:@"lwjgl.jar"])mobileLWJGL=YES;
                [cp addObject:path];continue;
            }
        }
        [cp addObject:[resources.path stringByAppendingPathComponent:file]];
    }
    if(plan[@"bootClasses"] && !plan[@"bootDirectory"])
        [cp addObject:[resources.path stringByAppendingPathComponent:plan[@"bootClasses"]]];
    // Minecraft and Log4j both open relative paths through native file APIs.
    if(plan && chdir(dir.fileSystemRepresentation)!=0)
        return @"[XYO-F105] Không thể mở thư mục làm việc của instance.";
    BOOL requested=[NSUserDefaults.standardUserDefaults boolForKey:@"javaExternalJIT"];
    BOOL hot=plan && requested && [plan[@"version"] isEqual:@"1.21.1"] &&
        [plan[@"java"] integerValue]==21 && mobileLWJGL && JITAvailable();
    CreateVM createVM=JNI_CreateJavaVM;
    if(hot){
        NSString *home=[NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"HotSpot21"];
        NSString *file=[home stringByAppendingPathComponent:@"lib/server/libjvm.dylib"];
        void *handle=dlopen(file.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
        CreateVM candidate=handle?(CreateVM)dlsym(handle,"JNI_CreateJavaVM"):NULL;
        if(candidate && candidate!=JNI_CreateJavaVM){
            createVM=candidate;root=home;
        }else {
            hot=NO;
            RunNote(dir,"[XYO-J316] HotSpot unavailable in signed app. Using Zero.");
        }
    }
    setenv("JAVA_HOME",root.fileSystemRepresentation,1);
    if(mobileLWJGL){
        if(diagnostics && [NSProcessInfo.processInfo.arguments containsObject:@"-XyoFrameTest"])
            setenv("XYO_TEST_FRAME",demo?"demo":"offline",1);
        BOOL software=[[NSUserDefaults.standardUserDefaults stringForKey:@"javaRenderer"] isEqual:@"softpipe"];
        if(demo && [NSProcessInfo.processInfo.arguments containsObject:@"-XyoProbeCPU"])software=YES;
        setenv("GALLIUM_DRIVER",software?"softpipe":"zink",1);
        // Request Zink's GL compatibility path, verified by drawing in XyoCheckContext.
        if(!software){
            setenv("MESA_GL_VERSION_OVERRIDE","3.2",1);
            setenv("MESA_GLSL_VERSION_OVERRIDE","150",1);
        }
        if(diagnostics && [NSProcessInfo.processInfo.arguments containsObject:@"-XyoMeasure"])
            setenv("XYO_MEASURE_RENDER","1",1);
        setenv("MESA_LOG_FILE",[dir stringByAppendingPathComponent:@"logs/mesa.log"].fileSystemRepresentation,1);
        if(!software){
            NSURL *cache=[[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"XyoZink" isDirectory:YES];
            if([NSFileManager.defaultManager createDirectoryAtURL:cache withIntermediateDirectories:YES attributes:nil error:nil]){
                setenv("MESA_GLSL_CACHE_DIR",cache.fileSystemRepresentation,1);
                setenv("MESA_SHADER_CACHE_DIR",cache.fileSystemRepresentation,1);
                setenv("MESA_GLSL_CACHE_MAX_SIZE","128M",1);
                setenv("MESA_SHADER_CACHE_MAX_SIZE","128M",1);
            }
            if(fastFrames)setenv("mesa_glthread","true",1);
        }
    }
    if(!hot)loadfunctions();
    NSArray<NSString *> *opts=@[hot?@"-XX:+TieredCompilation":@"-Xint",
        [NSString stringWithFormat:@"-Xms%ldm",(long)(plan?MIN(512,MAX(64,ram/2)):32)],@"-Xss1m",
        [NSString stringWithFormat:@"-Xmx%ldm",(long)MAX(256,ram)],
        [@"-Djava.class.path=" stringByAppendingString:[cp componentsJoinedByString:@":"]],
        [@"-Duser.home=" stringByAppendingString:dir],[@"-Duser.dir=" stringByAppendingString:dir],
        [@"-Djava.io.tmpdir=" stringByAppendingString:NSTemporaryDirectory()],
        @"-Dfile.encoding=UTF-8",@"-Dlog4j2.formatMsgNoLookups=true",
        [@"-XX:ErrorFile=" stringByAppendingString:[dir stringByAppendingPathComponent:@"logs/java-vm-error.log"]]];
    if(hot){
        opts=[opts arrayByAddingObjectsFromArray:@[@"-XX:-UseCompressedClassPointers",
            @"-XX:ReservedCodeCacheSize=96m",@"-XX:CICompilerCount=2",@"-Xshare:off",
            [@"-Djava.home=" stringByAppendingString:root]]];
        if(diagnostics && getenv("XYO_MEASURE_RENDER"))
            opts=[opts arrayByAddingObject:@"-Xlog:jit+compilation=debug:file=logs/xyo-jit.log:uptime,level:filecount=1,filesize=512K"];
    }
    if(fastFrames && ram>=1024){
        opts=[opts arrayByAddingObjectsFromArray:@[@"-XX:+UseG1GC",@"-XX:MaxGCPauseMillis=50",
            @"-XX:+UseStringDeduplication",@"-XX:SoftRefLRUPolicyMSPerMB=250"]];
    }else opts=[opts arrayByAddingObject:@"-XX:+UseSerialGC"];
    if(plan && diagnostics && getenv("XYO_MEASURE_RENDER")){
        if([NSProcessInfo.processInfo.arguments containsObject:@"-XyoProfile"])
            opts=[opts arrayByAddingObject:@"-Dxyo.profile=true"];
        if(demo && !hot && [plan[@"version"] isEqual:@"1.21.1"])opts=[opts arrayByAddingObject:@"-Dxyo.testIcon=1.21.1"];
        opts=[opts arrayByAddingObject:@"-Xlog:gc=info:file=logs/xyo-gc.log:uptime,level:filecount=1,filesize=512K"];
    }
    if(plan){
        opts=[opts arrayByAddingObjectsFromArray:@[@"-Dorg.lwjgl.glfw.checkThread0=false",
            @"-Dorg.lwjgl.system.allocator=system",@"-Djava.awt.headless=true",
            @"-Djdk.image.use.jvm.map=false",@"-Dlog4j2.disableJmx=true"]];
    }
    if(plan){
        NSString *native=NSBundle.mainBundle.privateFrameworksPath;
        opts=[opts arrayByAddingObjectsFromArray:@[
            [@"-Dorg.lwjgl.glfw.libname=" stringByAppendingString:[native stringByAppendingPathComponent:@"libglfw.dylib"]],
            [@"-Dorg.lwjgl.opengl.libname=" stringByAppendingString:[native stringByAppendingPathComponent:@"libOSMesa.8.dylib"]],
            [@"-Dorg.lwjgl.librarypath=" stringByAppendingString:native],
            [@"-Djava.library.path=" stringByAppendingString:native],
            [@"-Dorg.lwjgl.openal.libname=" stringByAppendingString:[native stringByAppendingPathComponent:@"libopenal.dylib"]],
             [@"-Duser.timezone=" stringByAppendingString:NSTimeZone.localTimeZone.name]]];
    }
    if(mobileLWJGL)opts=[opts arrayByAddingObject:@"-Dxyo.lwjgl=3.3.3"];
    if(plan && demo && [NSProcessInfo.processInfo.arguments containsObject:@"-XyoTraceJava"]){
        NSString *path=[dir stringByAppendingPathComponent:@"logs/boot-exceptions.log"];
        opts=[opts arrayByAddingObject:[NSString stringWithFormat:@"-Xlog:exceptions=info:file=%@:uptime,level,tags:filecount=1,filesize=2M",path]];
    }
    if([plan[@"logging"] length]){
        NSString *config=[resources.path stringByAppendingPathComponent:plan[@"logging"]];
        opts=[opts arrayByAddingObject:[@"-Dlog4j.configurationFile=" stringByAppendingString:config]];
    }
    if(plan && !hot){
        NSString *classes=plan[@"compatDirectory"];
        if(plan[@"bootDirectory"])classes=[@[classes,plan[@"bootDirectory"]] componentsJoinedByString:@":"];
        opts=[opts arrayByAddingObject:[@"-Xbootclasspath/a:" stringByAppendingString:classes]];
        // The mobile VM ships java.base alone. java.logging and jdk.unsupported
        // are on its bootstrap class path, so their qualified imports need
        // explicit JPMS exports. Keep package access closed to deep reflection.
        for(NSString *package in @[@"jdk.internal.loader",@"jdk.internal.logger",@"sun.util.logging",
                                   @"jdk.internal.access",@"jdk.internal.misc",@"jdk.internal.reflect",
                                   @"jdk.internal.vm.annotation",@"jdk.internal.perf",@"sun.reflect.misc",@"sun.nio.cs",@"jdk.internal.util",@"jdk.internal.util.jar"]){
            opts=[opts arrayByAddingObject:[NSString stringWithFormat:@"--add-exports=java.base/%@=ALL-UNNAMED",package]];
        }
    }
    JavaVMOption options[56]={0};
    if(opts.count>56)return @"[XYO-J314] Quá nhiều tùy chọn JVM.";
    for(NSUInteger i=0;i<opts.count;i++)options[i].optionString=(char*)opts[i].UTF8String;
    JavaVMInitArgs args={JNI_VERSION_1_8,(jint)opts.count,options,JNI_FALSE};
    JavaVM *vm=NULL;
    JNIEnv *env=NULL;
    if(plan){
        NSString *file=[dir stringByAppendingPathComponent:@"logs/java-console.log"];
        FILE *log=fopen(file.fileSystemRepresentation,"a");
        if(log){
            fprintf(log,"[Xyo] JNI_CreateJavaVM, %s (Java %ld libraries)\n",
                    hot?"OpenJDK HotSpot":"OpenJDK Zero",(long)[plan[@"java"] integerValue]);
            if(requested && !hot)fprintf(log,"[Xyo] [XYO-J315] External JIT unavailable. Using signed ARM64 and Zero.\n");
            fclose(log);
        }
    }
    jint rc=createVM(&vm,(void **)&env,&args);
    if(rc || !env)return [NSString stringWithFormat:@"[XYO-J303] JNI_CreateJavaVM (%d)",rc];
    if(!plan){
        jclass sys=(*env)->FindClass(env,"java/lang/System");
        jmethodID prop=sys?(*env)->GetStaticMethodID(env,sys,"getProperty","(Ljava/lang/String;)Ljava/lang/String;"):NULL;
        jstring val=prop?(*env)->CallStaticObjectMethod(env,sys,prop,JavaText(env,@"java.version")):NULL;
        return val?[NSString stringWithFormat:@"Java %@ started (System.getProperty)",Text(env,val)]:@"[XYO-J303] No Java property";
    }
    // OpenJDK Mobile's static JNI table may omit the address implementations.
    // Register the same OpenJDK functions from libdevice.a for both families.
    extern jstring Java_java_net_Inet6AddressImpl_getLocalHostName(JNIEnv *, jobject);
    extern jstring Java_java_net_Inet4AddressImpl_getLocalHostName(JNIEnv *, jobject);
    for (int ipv6=0;!hot && ipv6<2;ipv6++){
        jclass cls=(*env)->FindClass(env,ipv6?"java/net/Inet6AddressImpl":"java/net/Inet4AddressImpl");
        JNINativeMethod method={"getLocalHostName","()Ljava/lang/String;",
            ipv6?(void *)Java_java_net_Inet6AddressImpl_getLocalHostName:(void *)Java_java_net_Inet4AddressImpl_getLocalHostName};
        if(cls)(*env)->RegisterNatives(env,cls,&method,1);
        if((*env)->ExceptionCheck(env))(*env)->ExceptionClear(env);
        if(cls)(*env)->DeleteLocalRef(env,cls);
    }
    NSArray *argv=@[dir,plan[@"main"],@"--username",account[@"name"]?:@"Player",
        @"--version",plan[@"version"],@"--gameDir",dir,@"--assetsDir",[resources.path stringByAppendingPathComponent:@"assets"],
        @"--assetIndex",plan[@"index"],@"--uuid",[account[@"uuid"] stringByReplacingOccurrencesOfString:@"-" withString:@""]?:@"",
        @"--accessToken",token,@"--userType",online?@"msa":@"legacy",@"--versionType",@"release",
        @"--userProperties",@"{}"];
    if(mobileLWJGL){
        NSInteger w=[NSUserDefaults.standardUserDefaults integerForKey:@"javaWidth"];
        if(w!=720 && w!=1280)w=960;
        if(fastFrames)w=720;
        NSInteger h=w==720?334:w==1280?592:444;
        argv=[argv arrayByAddingObjectsFromArray:@[@"--width",@(w).stringValue,@"--height",@(h).stringValue]];
    }
    if(demo)argv=[argv arrayByAddingObject:@"--demo"];
    jclass entry=(*env)->FindClass(env,"studio/xyo/launcher/XyoEntry");
    jmethodID method=entry?(*env)->GetStaticMethodID(env,entry,"start","([Ljava/lang/String;)Ljava/lang/String;"):NULL;
    if(!method){(*env)->ExceptionClear(env);return @"[XYO-J309] Không đọc được bộ khởi động trong ứng dụng.";}
    if(mobileLWJGL && !XyoLinkGraphics(env,entry,!hot)){
        (*env)->ExceptionClear(env);
        return @"[XYO-G401] Không liên kết được lớp đồ họa iOS.";
    }
    if(fastFrames && mobileLWJGL && ![NSProcessInfo.processInfo.arguments containsObject:@"-XyoDisableAOT"]){
        extern void XyoStartKernels(JavaVM *,JNIEnv *,int,int);
        XyoStartKernels(vm,env,diagnostics && getenv("XYO_MEASURE_RENDER")!=NULL,
                        ![NSProcessInfo.processInfo.arguments containsObject:@"-XyoDisableOctaves"]);
    }
    jclass str=(*env)->FindClass(env,"java/lang/String");
    jobjectArray a=(*env)->NewObjectArray(env,(jsize)argv.count,str,NULL);
    for(NSUInteger i=0;a && i<argv.count;i++){
        jstring val=JavaText(env,argv[i]);
        if(!val)return @"[XYO-J310] Đối số khởi động không hợp lệ.";
        (*env)->SetObjectArrayElement(env,a,(jsize)i,val);
        (*env)->DeleteLocalRef(env,val);
    }
    jstring status=a?(*env)->CallStaticObjectMethod(env,entry,method,a):NULL;
    if((*env)->ExceptionCheck(env)){(*env)->ExceptionClear(env);return @"[XYO-J311] Lỗi trong lớp khởi động Java.";}
    return Text(env,status)?:@"[XYO-J312] Không có phản hồi từ Java.";
}

static void StartVerified(NSDictionary *plan,NSURL *root,NSURL *instance,NSDictionary *account,XyoPlayMode mode,
                  NSInteger ram,void (^finish)(NSString *message)) {
    NSThread *thread=[[NSThread alloc] initWithBlock:^{
        @autoreleasepool{
            NSString *message=RunVM(plan,root,instance,account,mode,ram);
            dispatch_async(dispatch_get_main_queue(),^{finish(message);});
        }
    }];
    thread.qualityOfService=NSQualityOfServiceUserInitiated;
    thread.stackSize=12*1024*1024;
    thread.name=@"Xyo Java";
    [thread start];
}
extern void XyoVerifyJavaLicense(NSDictionary *,NSDictionary *,BOOL,void (^)(NSDictionary *,NSString *));
void XyoStartJava(NSDictionary *plan,NSURL *root,NSURL *instance,NSDictionary *account,XyoPlayMode mode,
                  NSInteger ram,void (^finish)(NSString *message)){
    if(plan && (mode==XyoPlayUnavailable || XyoAccountMode(account)!=mode)){
        finish(@"[XYO-A409] Hồ sơ đã thay đổi. Hãy chọn lại tài khoản rồi nhấn Chơi.");return;
    }
    if(!plan || mode!=XyoPlayMicrosoft){
        StartVerified(plan,root,instance,account,mode,ram,finish);return;
    }
    XyoVerifyJavaLicense(account,CurrentSession(account),YES,^(NSDictionary *resolved,NSString *error){
        if(!resolved){finish(error);return;}
        StartVerified(plan,root,instance,resolved,mode,ram,finish);
    });
}
void XyoCheckJavaVM(void) {
    XyoStartJava(nil,nil,nil,nil,XyoPlayTrial,192,^(NSString *value){
        [value writeToFile:[Documents() stringByAppendingPathComponent:@"java-probe.txt"]
            atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}