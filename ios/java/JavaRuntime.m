#import "JavaRuntime.h"
#import <CommonCrypto/CommonDigest.h>
#include <compression.h>
#include <zlib.h>

extern size_t XyoClassZip(const uint8_t *,size_t,uint8_t *,size_t);

// Pinned Amethyst mobile archives. Offsets select just lib/modules or lib/rt.jar
// from that exact SHA-256 verified tar stream, ignoring its paths and executables.
NSDictionary *XyoClassArchive(NSInteger major) {
    NSArray *p=@{
        @8:@[@27539002,@"93df9064bfa8542abf038a0e9856f16f8865dc46",
              @"d39b627dfd96ef0224da3f36641c127da875c801a06ad4beceef02bd38807c59",
              @68,@27538812,@27531764,@105793536,@1842688,@66254556,
              @"d6f1860d6d4689fbda0358e2f02f6e4eca54bb861b08634b70c3e82da18897f7"],
        @17:@[@21928331,@"f8e79607b2e3fce2f33a6cfc833eabb63f32eb42",
              @"75e19f724afb6ffc86635fcbccc43e1e8b7345f0794261c745b16678561fe76f",
              @69,@21928139,@21921500,@108369920,@5927936,@81947362,
              @"ca0b3217e79e1875be5f6b64ff19bdf570a648de014417f0645cde070e72ceab"],
        @21:@[@24069623,@"9e5eefbc6904f9ce9e64450e43952f57c0dfe7ea",
              @"64043966e5e67e47bd244bb1e27f52367895674699f46693703ebd9a120b73fa",
              @69,@24069431,@24063052,@125924864,@5752320,@98311539,
              @"db01dc9661ecf10dc96f8f754c3970123ba1405bd31fee98426cc07941351af6"],
        @25:@[@24427867,@"55fe430fd6934e0c02bd0d1e45cc42e845409e21",
              @"3686cc278ff2d394b13cc449907259596451829bab0187786264c598dd6bd888",
              @69,@24427675,@24420952,@125795840,@5970944,@96691604,
              @"5245c2e8c58b2528c0c631db980b1a22d8d8cff07b7bc2568328738e20c8316b"]
    }[@(major)];
    if(!p)return nil;
    return @{@"url":[NSString stringWithFormat:@"https://assets.angelauramc.dev/openjdk/ios-arm64/jre%ld-ios-aarch64.zip",(long)major],
             @"size":p[0],@"sha1":p[1],@"archive":p[2],@"offset":p[3],@"compressed":p[4],@"xz":p[5],
             @"tar":p[6],@"start":p[7],@"length":p[8],@"digest":p[9],@"modules":@(major!=8)};
}
static BOOL Valid(NSData *data,NSString *sha){
    if(!data.length || data.length>UINT32_MAX)return NO;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes,(CC_LONG)data.length,digest);
    NSMutableString *actual=[NSMutableString string];
    for(int i=0;i<CC_SHA256_DIGEST_LENGTH;i++)[actual appendFormat:@"%02x",digest[i]];
    return [actual isEqual:sha];
}
BOOL XyoValidClasses(NSURL *file,NSDictionary *spec) {
    return Valid([NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil],spec[@"digest"]);
}
static BOOL Fail(NSError **error,NSInteger code,NSString *why) {
    *error=[NSError errorWithDomain:@"studio.xyo.java" code:code userInfo:@{NSLocalizedDescriptionKey:why}];
    return NO;
}
// Static OpenJDK Mobile cannot open a boot JAR during classLoader_init1.
// Expand the verified stored entries to a private cache. Never extract a path
// from the downloaded ZIP. ClassImage.c emitted this deterministic JAR.
static uint16_t Read16(const uint8_t *p){uint16_t x;memcpy(&x,p,2);return x;}
static uint32_t Read32(const uint8_t *p){uint32_t x;memcpy(&x,p,4);return x;}
NSString *XyoBootDirectory(NSURL *file,NSDictionary *spec,BOOL (^progress)(NSUInteger,NSUInteger),NSError **error) {
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *cache=[fm URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *dest=[cache URLByAppendingPathComponent:[@"classes-ios2-" stringByAppendingString:spec[@"digest"]] isDirectory:YES];
    if([fm fileExistsAtPath:[dest URLByAppendingPathComponent:@".complete"].path])return dest.path;
    NSData *jar=[NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:error];
    if(!Valid(jar,spec[@"digest"]))return nil;
    NSURL *temp=[cache URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    if(![fm createDirectoryAtURL:temp withIntermediateDirectories:YES attributes:nil error:error])return nil;
    const uint8_t *p=jar.bytes;
    size_t n=jar.length,off=0;
    NSUInteger entries=Read16(p+n-12),written=0;
    NSMutableSet *dirs=[NSMutableSet set];
    BOOL ok=progress(0,entries);
    while(ok && off+30<=n && Read32(p+off)==0x04034b50)@autoreleasepool {
        size_t length=Read32(p+off+18),nameLen=Read16(p+off+26);
        size_t data=off+30+nameLen;
        if(data+length>n || Read16(p+off+8)!=0 || Read16(p+off+28)!=0)break;
        NSString *name=[[NSString alloc] initWithBytes:p+off+30 length:nameLen encoding:NSUTF8StringEncoding];
        if(!name.length || [name hasPrefix:@"/"] || [name.pathComponents containsObject:@".."])break;
        // The signed VM includes java.net but no native libextnet. Let java.base
        // choose its built-in standard socket provider, just as in a jlink image
        // built without the optional jdk.net module. Keep the original JAR intact.
        if([name hasPrefix:@"jdk/net/"]){
            off=data+length;written++;continue;
        }
        NSURL *out=[temp URLByAppendingPathComponent:name];
        NSString *parent=out.URLByDeletingLastPathComponent.path;
        if(![dirs containsObject:parent]){
            if(![fm createDirectoryAtPath:parent withIntermediateDirectories:YES attributes:nil error:error])break;
            [dirs addObject:parent];
        }
        NSData *d=[NSData dataWithBytesNoCopy:(void *)(p+data) length:length freeWhenDone:NO];
        if(![d writeToURL:out options:0 error:error])break;
        off=data+length;written++;
        if(written%160==0)ok=progress(written,entries);
    }
    BOOL ready=ok && written==entries && entries && off+4<=n && Read32(p+off)==0x02014b50;
    if(ready && [[NSData data] writeToURL:[temp URLByAppendingPathComponent:@".complete"] options:0 error:error] &&
       [fm moveItemAtURL:temp toURL:dest error:error]){
        progress(entries,entries);
        return dest.path;
    }
    [fm removeItemAtURL:temp error:nil];
    if(!*error)Fail(error,139,@"Không thể chuẩn bị thư mục lớp Java.");
    return nil;
}
BOOL XyoExtractClasses(NSData *archive,NSDictionary *spec,NSURL *dest,
                       BOOL (^progress)(NSString *,long long,long long),NSError **error){
    if(!Valid(archive,spec[@"archive"]))return Fail(error,132,@"Sai SHA-256 của gói thư viện Java.");
    size_t xz=[spec[@"xz"] unsignedIntegerValue],tar=[spec[@"tar"] unsignedIntegerValue];
    size_t start=[spec[@"start"] unsignedIntegerValue],length=[spec[@"length"] unsignedIntegerValue];
    size_t total=xz+tar+length;
    if(!progress(@"ZIP",0,total))return NO;
    NSMutableData *stream=[NSMutableData dataWithLength:xz];
    z_stream z={0};
    z.next_in=(Bytef *)archive.bytes+[spec[@"offset"] unsignedIntegerValue];z.avail_in=[spec[@"compressed"] unsignedIntValue];
    z.next_out=stream.mutableBytes;z.avail_out=(uInt)xz;
    if(inflateInit2(&z,-MAX_WBITS)!=Z_OK)return Fail(error,133,@"Không khởi tạo được bộ giải nén ZIP.");
    int result=inflate(&z,Z_FINISH);inflateEnd(&z);
    if(result!=Z_STREAM_END || z.total_out!=xz)return Fail(error,134,@"Không đọc được dữ liệu XZ.");
    compression_stream decoder={0};
    if(compression_stream_init(&decoder,COMPRESSION_STREAM_DECODE,COMPRESSION_LZMA)==COMPRESSION_STATUS_ERROR)
        return Fail(error,135,@"iOS không khởi tạo được bộ giải nén XZ.");
    decoder.src_ptr=stream.bytes;decoder.src_size=xz;
    const size_t chunk=2*1024*1024;
    NSMutableData *buf=[NSMutableData dataWithLength:chunk],*image=[NSMutableData dataWithLength:length];
    size_t position=0;
    compression_status status;
    do {
        decoder.dst_ptr=buf.mutableBytes;decoder.dst_size=chunk;
        status=compression_stream_process(&decoder,COMPRESSION_STREAM_FINALIZE);
        size_t wrote=chunk-decoder.dst_size;
        if(status==COMPRESSION_STATUS_ERROR || position+wrote>tar || (!wrote && status==COMPRESSION_STATUS_OK))break;
        size_t first=MAX(start,position),last=MIN(start+length,position+wrote);
        if(first<last)memcpy((uint8_t *)image.mutableBytes+first-start,(const uint8_t *)buf.bytes+first-position,last-first);
        position+=wrote;
        if(!progress(@"TAR.XZ",xz+position,total)){compression_stream_destroy(&decoder);return NO;}
    }while(status==COMPRESSION_STATUS_OK);
    compression_stream_destroy(&decoder);
    if(status!=COMPRESSION_STATUS_END || position!=tar)return Fail(error,136,@"Không giải nén được tệp TAR.XZ trên thiết bị.");
    NSData *jar=image;
    if([spec[@"modules"] boolValue]){
        NSMutableData *classes=[NSMutableData dataWithLength:length];
        size_t n=XyoClassZip(image.bytes,length,classes.mutableBytes,length);
        if(!n)return Fail(error,137,@"Bố cục thư viện Java không được hỗ trợ.");
        classes.length=n;jar=classes;
    }
    if(!Valid(jar,spec[@"digest"]))return Fail(error,138,@"Mã kiểm tra của thư viện lớp Java không khớp.");
    if(![jar writeToURL:dest options:NSDataWritingAtomic error:error])return NO;
    return progress(@"classes.jar",total,total);
}
