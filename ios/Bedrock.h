#import "Workspace.h"
#import <IriOpticShaders/IRIBedrockFrame.h>

NS_ASSUME_NONNULL_BEGIN

/// A game integration must render in Xyo's process on the supplied Metal
/// device, supply its own geometry each frame, and handle the normal path
/// when the client reports that no shader pack is selected.
@protocol XyoBedrockRuntime <NSObject>
@property(nonatomic,readonly) NSString *gameVersion;
@property(nonatomic,readonly) id<MTLDevice> device;
- (void)startFrom:(UIViewController *)controller
           client:(IRIBedrockClient *)client
       completion:(void (^)(NSError * _Nullable error))finished;
@end

#ifdef XYO_EMBEDDED
UIViewController *XyoCreateGameMenu(id<XyoBedrockRuntime> runtime);
#else
/// Only recognizes components already linked to this application.
id<XyoBedrockRuntime> _Nullable XyoLinkedBedrockRuntime(void);
#endif

@interface XyoBedrock : NSObject
- (instancetype)initWithHost:(UIViewController *)host
                     runtime:(nullable id<XyoBedrockRuntime>)runtime
                     refresh:(XyoAction)refresh;
- (void)populate:(UIStackView *)stack;
@end
NS_ASSUME_NONNULL_END
