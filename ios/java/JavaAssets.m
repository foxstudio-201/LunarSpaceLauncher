#import "JavaAssets.h"
#import "JavaRuntime.h"
#import <CommonCrypto/CommonDigest.h>

static NSError *Issue(NSInteger code,NSString *message) {
    return [NSError errorWithDomain:@"studio.xyo.java" code:code userInfo:@{NSLocalizedDescriptionKey:message}];
}
static BOOL SafePart(NSString *s) {
    return [s isKindOfClass:NSString.class] && s.length && ![s hasPrefix:@"."] && s.length<160 &&
        [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"/\\:"]].location==NSNotFound &&
        [s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound;
}
static BOOL SafePath(NSString *s) {
    if(![s isKindOfClass:NSString.class] || !s.length)return NO;
    for(NSString *c in [s componentsSeparatedByString:@"/"])if(!SafePart(c))return NO;
    return YES;
}
static BOOL Digest(NSString *sha) {
    return [sha isKindOfClass:NSString.class] && sha.length==40 &&
        [sha rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"].invertedSet].location==NSNotFound;
}
static BOOL Matches(NSData *d,NSString *expected,NSNumber *size) {
    if(!d.length || (size && d.length!=size.unsignedLongLongValue) || d.length>UINT32_MAX)return NO;
    if(!expected)return YES;
    if(!Digest(expected))return NO;
    unsigned char buf[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(d.bytes,(CC_LONG)d.length,buf);
    static const char digits[]="0123456789abcdef";
    const char *hex=expected.UTF8String;
    for(int i=0;i<CC_SHA1_DIGEST_LENGTH;i++)
        if(hex[2*i]!=digits[buf[i]>>4] || hex[2*i+1]!=digits[buf[i]&15])return NO;
    return YES;
}
static BOOL Source(NSURL *url) {
    return [url.scheme isEqual:@"https"] && !url.user && !url.password && !url.port &&
        [@[@"assets.angelauramc.dev",@"piston-meta.mojang.com",@"piston-data.mojang.com",@"launchermeta.mojang.com",
           @"launcher.mojang.com",@"libraries.minecraft.net",@"resources.download.minecraft.net"] containsObject:url.host.lowercaseString];
}
static NSDictionary *Object(NSData *d) {
    id v=d?[NSJSONSerialization JSONObjectWithData:d options:0 error:nil]:nil;
    return [v isKindOfClass:NSDictionary.class]?v:nil;
}
static BOOL GenericLibrary(NSDictionary *lib) {
    if([lib[@"name"] containsString:@":natives-"])return NO;
    NSArray *rules=lib[@"rules"];
    BOOL allow=!rules.count;
    for(NSDictionary *rule in rules) {
        NSString *os=rule[@"os"][@"name"];
        if(os.length || rule[@"features"])continue;
        allow=[rule[@"action"] isEqual:@"allow"];
    }
    return allow;
}

@interface XyoJavaAssets ()
@property(atomic,readwrite) BOOL stopped;
@end
@implementation XyoJavaAssets {
    NSURLSession *_session;
    NSURL *_root;
    NSString *_base;
    XyoDownloadProgress _progress;
    long long _doneBytes;
    NSUInteger _done;

}
- (instancetype)init {
    if((self=[super init])){
        NSURLSessionConfiguration *cfg=NSURLSessionConfiguration.ephemeralSessionConfiguration;
        cfg.HTTPMaximumConnectionsPerHost=6;
        cfg.timeoutIntervalForRequest=26;
        cfg.timeoutIntervalForResource=150;
        cfg.URLCache=nil;
        cfg.allowsCellularAccess=NO;
        _session=[NSURLSession sessionWithConfiguration:cfg];
    }
    return self;
}
- (void)cancel {
    self.stopped=YES;
    [_session getAllTasksWithCompletionHandler:^(NSArray<NSURLSessionTask *> *tasks){for(NSURLSessionTask *t in tasks)[t cancel];}];
}
- (void)report:(NSString *)stage file:(NSString *)detail done:(NSUInteger)done count:(NSUInteger)count bytes:(long long)bytes total:(long long)total {
    dispatch_async(dispatch_get_main_queue(),^{self->_progress(stage,detail,done,count,bytes,total);});
}
- (NSData *)fetch:(NSDictionary *)spec file:(NSString *)file error:(NSError **)err {
    return [self fetch:spec file:file partial:nil error:err];
}
- (NSData *)fetch:(NSDictionary *)spec file:(NSString *)file partial:(void (^)(long long))partial error:(NSError **)err {
    NSURL *u=[NSURL URLWithString:spec[@"url"]?:@""];
    NSString *sha=spec[@"sha1"];
    NSNumber *size=spec[@"size"];
    if(!Source(u) || !SafePath(file) || !Digest(sha)) {
        *err=Issue(102,@"Đường dẫn hoặc mã SHA-1 không hợp lệ.");return nil;
    }
    NSURL *dest=[_root URLByAppendingPathComponent:file];
    NSString *base=_base;
    if(![dest.URLByResolvingSymlinksInPath.path hasPrefix:base]){
        *err=Issue(103,@"Đường dẫn vượt ra ngoài thư mục tài nguyên.");return nil;
    }
    NSData *cached=[NSData dataWithContentsOfURL:dest options:NSDataReadingMappedIfSafe error:nil];
    if(Matches(cached,sha,size))return cached;
    if(![NSFileManager.defaultManager createDirectoryAtURL:dest.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:err])return nil;
    NSError *why=nil;
    for(int attempt=0;attempt<4 && !self.stopped;attempt++) {
        @autoreleasepool {
            if(attempt > 0)[NSThread sleepForTimeInterval:0.65*attempt*attempt];
            __block NSData *received=nil;
            __block NSError *problem=nil;
            dispatch_semaphore_t sem=dispatch_semaphore_create(0);
            if(self.stopped)break;
            NSURLSessionDataTask *t=[_session dataTaskWithURL:u completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
                NSHTTPURLResponse *http=(NSHTTPURLResponse *)response;
                if(error)problem=Issue(110,[NSString stringWithFormat:@"%@ · %@ (%ld)",u.host,error.localizedDescription,(long)error.code]);
                else if(!Source(response.URL) || http.statusCode!=200)problem=Issue(111,[NSString stringWithFormat:@"HTTP %ld · %@",(long)http.statusCode,file]);
                else if(!Matches(data,sha,size))problem=Issue(112,[NSString stringWithFormat:@"Sai kích thước hoặc SHA-1 · %@",file]);
                else received=data;
                dispatch_semaphore_signal(sem);
            }];
            [t resume];
            while(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,180*NSEC_PER_MSEC))){
                if(self.stopped)[t cancel];
                else if(partial && t.countOfBytesReceived>0)partial(t.countOfBytesReceived);
            }
            if(!received){why=problem;continue;}
            NSError *e=nil;
            if(![received writeToURL:dest options:NSDataWritingAtomic error:&e]){
                *err=Issue(120,e.localizedDescription);return nil;
            }
            return received;
        }
    }
    *err=self.stopped?Issue(101,@"Đã tạm dừng. Các tệp đã kiểm tra vẫn được giữ lại."):why;
    return nil;
}
- (NSDictionary *)resolve:(NSString *)version jobs:(NSMutableArray *)jobs error:(NSError **)err {
    if(!SafePart(version)){*err=Issue(104,@"Tên phiên bản không hợp lệ.");return nil;}
    [self report:@"Danh mục phiên bản" file:@"version_manifest_v2.json" done:0 count:2 bytes:0 total:0];
    NSURL *cache=[_root URLByAppendingPathComponent:@"version_manifest_v2.json"];
    NSURL *indexURL=[NSURL URLWithString:@"https://piston-meta.mojang.com/mc/game/version_manifest_v2.json"];
    // Released versions are immutable. A fresh verified manifest avoids a
    // network round trip on every Play. Unknown versions always refresh.
    __block NSDictionary *manifest=nil;
    NSDictionary *attrs=[NSFileManager.defaultManager attributesOfItemAtPath:cache.path error:nil];
    if(attrs.fileModificationDate && (self.preferCachedManifest || fabs(attrs.fileModificationDate.timeIntervalSinceNow)<86400)){
        NSDictionary *saved=Object([NSData dataWithContentsOfURL:cache]);
        if([saved[@"versions"] isKindOfClass:NSArray.class]){
            for(id v in saved[@"versions"])if([v isKindOfClass:NSDictionary.class] &&
                [v[@"id"] isEqual:version] && Digest(v[@"sha1"]) && Source([NSURL URLWithString:v[@"url"]?:@""])){
                manifest=saved;break;
            }
        }
    }
    if(!manifest){
        dispatch_semaphore_t sem=dispatch_semaphore_create(0);
        NSURLSessionDataTask *task=[_session dataTaskWithURL:indexURL completionHandler:^(NSData *d,NSURLResponse *r,NSError *e){
            if(!e && Source(r.URL) && [(NSHTTPURLResponse *)r statusCode]==200 && d.length<16*1024*1024){
                NSDictionary *parsed=Object(d);
                if([parsed[@"versions"] isKindOfClass:NSArray.class]){
                    manifest=parsed;
                    [d writeToURL:cache options:NSDataWritingAtomic error:nil];
                }
            }
            dispatch_semaphore_signal(sem);
        }];
        [task resume];
        if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,30*NSEC_PER_SEC))){
            [task cancel];*err=Issue(113,@"Hết thời gian tra danh mục Mojang.");return nil;
        }
    }
    if(!manifest)manifest=Object([NSData dataWithContentsOfURL:cache]);
    NSDictionary *row=nil;
    for(NSDictionary *v in manifest[@"versions"])if([v[@"id"] isEqual:version]){row=v;break;}
    if(!row){*err=Issue(114,manifest?@"Không có phiên bản này trong danh mục Mojang.":@"Không tải được danh mục Mojang. Hãy kiểm tra Wi-Fi.");return nil;}
    NSString *vbase=[NSString stringWithFormat:@"versions/%@/%@",version,version];
    [self report:@"Danh mục phiên bản" file:[version stringByAppendingString:@".json"] done:1 count:2 bytes:0 total:0];
    NSDictionary *meta=Object([self fetch:row file:[vbase stringByAppendingString:@".json"] error:err]);
    if(![meta[@"id"] isEqual:version] || ![meta[@"libraries"] isKindOfClass:NSArray.class]){
        if(!*err)*err=Issue(115,@"Mô tả phiên bản bị thiếu.");return nil;
    }
    [self report:@"Danh mục phiên bản" file:version done:2 count:2 bytes:0 total:0];
    NSDictionary *idx=meta[@"assetIndex"];
    if(!SafePart(idx[@"id"])){*err=Issue(116,@"Không tìm thấy chỉ mục tài nguyên.");return nil;}
    NSString *idxPath=[NSString stringWithFormat:@"assets/indexes/%@.json",idx[@"id"]];
    [self report:@"Chỉ mục tài nguyên" file:idxPath.lastPathComponent done:0 count:1 bytes:0 total:0];
    NSDictionary *objects=Object([self fetch:idx file:idxPath error:err])[@"objects"];
    if(![objects isKindOfClass:NSDictionary.class] || !objects.count){
        if(!*err)*err=Issue(117,@"Chỉ mục tài nguyên trống.");return nil;
    }
    [self report:@"Chỉ mục tài nguyên" file:idxPath.lastPathComponent done:1 count:1 bytes:0 total:0];
    NSMutableSet *paths=[NSMutableSet set];
    NSMutableArray *cp=[NSMutableArray array];
    BOOL (^add)(NSDictionary *,NSString *)=^BOOL(NSDictionary *src,NSString *path){
        if(!SafePath(path)||!Digest(src[@"sha1"])||![src[@"size"] isKindOfClass:NSNumber.class] ||
           ![src[@"url"] isKindOfClass:NSString.class]||!Source([NSURL URLWithString:src[@"url"]]))return NO;
        if(![paths containsObject:path]){
            [jobs addObject:@{@"file":path,@"spec":src}];
            [paths addObject:path];
        }
        return YES;
    };
    NSString *jar=[vbase stringByAppendingString:@".jar"];
    if(!add(meta[@"downloads"][@"client"],jar)){*err=Issue(118,@"Thiếu tệp game từ Mojang.");return nil;}
    for(NSDictionary *lib in meta[@"libraries"]){
        if(!GenericLibrary(lib))continue;
        NSDictionary *a=lib[@"downloads"][@"artifact"];
        if(!a)continue;
        NSString *path=[@"libraries/" stringByAppendingString:a[@"path"]?:@""];
        if(!add(a,path)){*err=Issue(119,@"Địa chỉ thư viện không được hỗ trợ.");return nil;}
        [cp addObject:path];
    }
    [cp addObject:jar];
    NSDictionary *logging=meta[@"logging"][@"client"][@"file"];
    if(logging && !add(logging,[@"assets/log_configs/" stringByAppendingString:logging[@"id"]?:@""])){
        *err=Issue(121,@"Mô tả cấu hình nhật ký không hợp lệ.");return nil;
    }
    for(NSString *logical in [objects.allKeys sortedArrayUsingSelector:@selector(compare:)]){
        NSDictionary *a=objects[logical];
        NSString *hash=a[@"hash"];
        if(!Digest(hash)||!a[@"size"]){*err=Issue(122,@"Thiếu mã SHA-1 của tài nguyên.");return nil;}
        NSString *sub=[NSString stringWithFormat:@"%@/%@",[hash substringToIndex:2],hash];
        NSDictionary *spec=@{@"label":logical,@"sha1":hash,@"size":a[@"size"],@"url":[@"https://resources.download.minecraft.net/" stringByAppendingString:sub]};
        if(!add(spec,[@"assets/objects/" stringByAppendingString:sub])){*err=Issue(123,@"Tài nguyên không hợp lệ.");return nil;}
    }
    NSString *config=logging?[@"assets/log_configs/" stringByAppendingString:logging[@"id"]]:@"";
    return @{@"logging":config,@"version":version,@"index":idx[@"id"],@"java":meta[@"javaVersion"][@"majorVersion"]?:@8,
             @"main":meta[@"mainClass"]?:@"",@"classPath":cp,@"objects":@(objects.count),@"files":@(jobs.count)};
}

- (NSString *)javaClasses:(NSInteger)required error:(NSError **)error {
    NSInteger major=required<=8?8:required<=17?17:required<=21?21:required<=25?25:0;
    NSDictionary *spec=XyoClassArchive(major);
    if(!spec){*error=Issue(131,@"Chưa có bộ thư viện Java cho phiên bản này.");return nil;}
    NSString *dirname=[NSString stringWithFormat:@"runtime/java-%ld",(long)major];
    NSString *path=[dirname stringByAppendingPathComponent:@"classes.jar"];
    NSURL *out=[_root URLByAppendingPathComponent:path];
    if(![out.URLByResolvingSymlinksInPath.path hasPrefix:[_root.URLByResolvingSymlinksInPath.path stringByAppendingString:@"/"]]){
        *error=Issue(103,@"Thư mục Java không hợp lệ.");return nil;
    }
    NSString *file=[spec[@"url"] lastPathComponent];
    NSString *name=[NSString stringWithFormat:@"Kiểm tra Java %ld",(long)major];
    [self report:name file:@"classes.jar" done:0 count:1 bytes:0 total:0];
    BOOL ready=XyoValidClasses(out,spec);
    [self report:name file:ready?@"classes.jar":@"Cần tải thư viện lớp" done:1 count:1 bytes:0 total:0];
    if(ready)return path;
    NSString *stage=[NSString stringWithFormat:@"Tải Java %ld · thư viện lớp",(long)major];
    long long size=[spec[@"size"] longLongValue];
    [self report:stage file:file done:0 count:1 bytes:0 total:size];
    NSData *archive=[self fetch:spec file:[dirname stringByAppendingPathComponent:file] partial:^(long long n){
        [self report:stage file:file done:0 count:1 bytes:MIN(size-1,n) total:size];
    } error:error];
    if(!archive || self.stopped)return nil;
    [self report:stage file:file done:1 count:1 bytes:size total:size];
    NSString *unpack=[NSString stringWithFormat:@"Giải nén Java %ld",(long)major];
    BOOL ok=XyoExtractClasses(archive,spec,out,^BOOL(NSString *part,long long n,long long length){
        [self report:unpack file:part done:n==length count:1 bytes:n total:length];return !self.stopped;
    },error);
    return ok?path:nil;
}
- (void)runBatch:(NSArray *)batch stage:(NSString *)stage total:(long long)total error:(NSError **)error {
    __block NSUInteger next=0,done=0;
    __block long long complete=0,inflight=0;
    __block NSTimeInterval last=0;
    __block NSError *failure=nil;
    NSString *(^label)(NSDictionary *)=^NSString *(NSDictionary *job){return job[@"spec"][@"label"]?:[job[@"file"] lastPathComponent];};
    [self report:stage file:label(batch.firstObject) done:0 count:batch.count bytes:0 total:total];
    void (^emit)(NSString *)=^(NSString *file){
        NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
        if(now-last>=.16 || done==batch.count){
            last=now;
            [self report:stage file:file done:done count:batch.count bytes:complete+inflight total:total];
        }
    };
    dispatch_apply(MIN(6,batch.count),dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^(size_t worker){
        for(;;) @autoreleasepool {
            NSDictionary *job;
            @synchronized(batch) {
                if(self.stopped || failure || next==batch.count)break;
                job=batch[next++];
            }
            NSError *problem=nil;
            NSString *file=label(job);
            __block long long current=0;
            NSData *data=[self fetch:job[@"spec"] file:job[@"file"] partial:^(long long n){
                @synchronized(batch){
                    long long change=MAX(0,MIN(n,[job[@"spec"][@"size"] longLongValue]-1)-current);
                    current+=change;inflight+=change;emit(file);
                }
            } error:&problem];
            @synchronized(batch) {
                inflight-=current;
                if(!data){
                    if(!failure)failure=problem?:Issue(124,@"Tệp tải xuống trống.");
                    break;
                }
                done++;complete+=data.length;emit(file);
            }
        }
    });
    if(failure)*error=failure;
    _done+=done;_doneBytes+=complete;
}
- (void)prepare:(NSString *)version resources:(NSURL *)resources instance:(NSURL *)instance
       progress:(XyoDownloadProgress)progress finished:(void (^)(NSDictionary *,NSError *))finished {
    _root=resources;_progress=[progress copy];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        @autoreleasepool {
            __block NSError *failure=nil;
            NSFileManager *fm=NSFileManager.defaultManager;
            NSURL *logs=[instance URLByAppendingPathComponent:@"logs" isDirectory:YES];
            [fm createDirectoryAtURL:logs withIntermediateDirectories:YES attributes:nil error:&failure];
            if(!failure)[fm createDirectoryAtURL:resources withIntermediateDirectories:YES attributes:nil error:&failure];
            self->_base=[resources.URLByResolvingSymlinksInPath.path stringByAppendingString:@"/"];
            NSMutableArray *jobs=[NSMutableArray array];
            NSDictionary *plan=failure?nil:[self resolve:version jobs:jobs error:&failure];
            if(plan && !failure && !self.stopped){
                NSString *extra=[self javaClasses:[plan[@"java"] integerValue] error:&failure];
                if(extra){
                    NSMutableDictionary *resolved=plan.mutableCopy;
                    resolved[@"bootClasses"]=extra;
                    NSInteger required=[plan[@"java"] integerValue];
                    NSInteger major=required<=8?8:required<=17?17:required<=21?21:25;
                    NSURL *base=[NSBundle.mainBundle.bundleURL URLByAppendingPathComponent:@"lib"];
                    NSString *digest=[NSString stringWithContentsOfURL:[base URLByAppendingPathComponent:@"compat.sha256"] encoding:NSASCIIStringEncoding error:&failure];
                    NSString *compat=digest.length==64?XyoBootDirectory([base URLByAppendingPathComponent:@"java-compat.jar"],
                        @{@"digest":digest},^BOOL(NSUInteger n,NSUInteger count){
                            [self report:@"Thư viện máy ảo" file:@"java-compat.jar" done:n count:count bytes:0 total:0];
                            return !self.stopped;
                        },&failure):nil;
                    if(compat)resolved[@"compatDirectory"]=compat;
                    else if(!failure)failure=Issue(140,@"Không thể chuẩn bị lớp chuẩn của máy ảo.");
                    if(major>8 && !failure){
                        NSString *folder=XyoBootDirectory([resources URLByAppendingPathComponent:extra],XyoClassArchive(major),^BOOL(NSUInteger n,NSUInteger count){
                            [self report:@"Chuẩn bị lớp Java" file:@"classes.jar" done:n count:count bytes:0 total:0];
                            return !self.stopped;
                        },&failure);
                        if(folder)resolved[@"bootDirectory"]=folder;
                        else if(!failure)failure=Issue(139,@"Thiếu thư mục lớp Java.");
                    }
                    plan=resolved;
                } else if(!failure)failure=Issue(130,@"Thiếu thư viện lớp Java.");
            }
            NSArray *sets=@[@[@"versions/",@"Tệp game"],@[@"libraries/",@"Thư viện"],
                            @[@"assets/log_configs/",@"Cấu hình nhật ký"],@[@"assets/objects/",@"Tài nguyên game"]];
            for(NSArray *set in sets){
                if(!plan || failure || self.stopped)break;
                NSMutableArray *batch=[NSMutableArray array];long long total=0;
                for(NSDictionary *job in jobs)if([job[@"file"] hasPrefix:set[0]]){
                    [batch addObject:job];total+=[job[@"spec"][@"size"] longLongValue];
                }
                if(batch.count)[self runBatch:batch stage:set[1] total:total error:&failure];
            }
            if(self.stopped) failure=Issue(101,@"Đã tạm dừng. Lần sau chỉ tải tệp còn thiếu hoặc bị lỗi.");
            if(!failure && (!plan || self->_done!=jobs.count))failure=Issue(125,@"Chưa đủ tệp để khởi động.");
            if(!failure){
                NSMutableDictionary *saved=plan.mutableCopy;
                [saved removeObjectForKey:@"bootDirectory"];
                [saved removeObjectForKey:@"compatDirectory"];
                saved[@"bytes"]=@(self->_doneBytes);
                saved[@"verified"]=@(self->_done);
                saved[@"resourceDirectory"]=resources.lastPathComponent;
                saved[@"verifiedAt"]=@(NSDate.date.timeIntervalSince1970);
                NSData *json=[NSJSONSerialization dataWithJSONObject:saved options:NSJSONWritingSortedKeys error:&failure];
                if(json)[json writeToURL:[logs URLByAppendingPathComponent:@"java-assets.json"] options:NSDataWritingAtomic error:&failure];
            }
            [self->_session finishTasksAndInvalidate];
            dispatch_async(dispatch_get_main_queue(),^{self->_progress=nil;finished(failure?nil:plan,failure);});
        }
    });
}
@end
