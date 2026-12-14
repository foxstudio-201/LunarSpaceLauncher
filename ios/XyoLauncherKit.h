#import <UIKit/UIKit.h>
#import <IriOpticShaders/IRIBedrockFrame.h>

NS_ASSUME_NONNULL_BEGIN
@class XyoGameLauncher;

@protocol XyoGameHost <NSObject>
/// Called on the main thread after the launcher has relinquished the screen.
/// Stop issuing world frames before calling exit on failure or return to the menu.
- (void)xyoLauncher:(XyoGameLauncher *)launcher
       playUntilExit:(void (^)(NSError * _Nullable error))exit;
@end

/// The game owns this session and its own window, main function and Metal queue.
@interface XyoGameLauncher : NSObject
/// Install on the game's root controller before its first visible frame.
/// Keep the game paused until playUntilExit. Retain the result for the controller's lifetime.
+ (nullable instancetype)installOnController:(UIViewController<XyoGameHost> *)controller
                                gameVersion:(NSString *)version
                                     device:(id<MTLDevice>)device
                                      error:(NSError * _Nullable * _Nullable)error;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;

/// Invoke on the serial world render queue with the host's actual scene before HUD drawing.
/// YES means the world was encoded. The caller still owns HUD, present and commit.
/// NO without error means render normally. Discard an uncommitted buffer on error.
- (BOOL)encodeWorld:(IRIBedrockFrame *)frame
           commands:(id<MTLCommandBuffer>)commands
           drawable:(id<CAMetalDrawable>)drawable
              error:(NSError * _Nullable * _Nullable)error;

/// Query on the main thread. A pending pack has not yet been presented by Metal.
- (void)shaderStatus:(void (^)(NSDictionary *status))reply;
@end
NS_ASSUME_NONNULL_END
