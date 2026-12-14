#import <Foundation/Foundation.h>

typedef void (^XyoDownloadProgress)(NSString *stage, NSString *detail, NSUInteger done, NSUInteger count, long long bytes, long long total);
@interface XyoJavaAssets : NSObject
@property(atomic,readonly) BOOL stopped;
@property(nonatomic) BOOL preferCachedManifest;
- (void)cancel;
- (void)prepare:(NSString *)version resources:(NSURL *)resources instance:(NSURL *)instance
       progress:(XyoDownloadProgress)progress
       finished:(void (^)(NSDictionary *plan,NSError *error))finished;
@end
