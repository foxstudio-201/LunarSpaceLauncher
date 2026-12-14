#import <Foundation/Foundation.h>
NSDictionary *XyoClassArchive(NSInteger major);
NSString *XyoBootDirectory(NSURL *file,NSDictionary *spec,BOOL (^progress)(NSUInteger,NSUInteger),NSError **error);
BOOL XyoValidClasses(NSURL *file,NSDictionary *spec);
BOOL XyoExtractClasses(NSData *archive,NSDictionary *spec,NSURL *dest,
                       BOOL (^progress)(NSString *,long long,long long),NSError **error);
