#import <Foundation/Foundation.h>
#import "PlayMode.h"
void XyoCheckJavaVM(void);
void XyoStartJava(NSDictionary *plan,NSURL *root,NSURL *instance,NSDictionary *account,XyoPlayMode mode,
                  NSInteger ram,void (^finish)(NSString *message));
NSString *XyoJavaRoot(void);
