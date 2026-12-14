#import "XyoLauncherKit.h"
#import "Bedrock.h"

static NSError *HostError(NSInteger code, NSString *reason) {
    return [NSError errorWithDomain:@"studio.xyo.launcher.host" code:code
                           userInfo:@{NSLocalizedDescriptionKey:reason}];
}

@interface XyoGameLauncher () <XyoBedrockRuntime>
@property(atomic,strong,nullable) IRIBedrockClient *renderClient;
@end

@implementation XyoGameLauncher {
    __weak UIViewController<XyoGameHost> *_game;
    UIViewController *_menu;
    __weak XyoSplash *_splash;
    NSUInteger _session;
    BOOL _firstFrame;
    NSInteger _lastDimension;
}
@synthesize gameVersion=_gameVersion, device=_device;

+ (instancetype)installOnController:(UIViewController<XyoGameHost> *)controller
                        gameVersion:(NSString *)version device:(id<MTLDevice>)device
                              error:(NSError **)error {
    if (![NSThread isMainThread] || !device ||
        ![controller respondsToSelector:@selector(xyoLauncher:playUntilExit:)]) {
        if (error) *error=HostError(1,@"Cần màn hình game và thiết bị Metal trên luồng chính.");
        return nil;
    }
    NSURL *url=[XyoResources() URLForResource:@"Bedrock" withExtension:@"plist"];
    NSString *expected=url ? [NSDictionary dictionaryWithContentsOfURL:url][@"Version"] : nil;
    if (!expected.length || ![expected isEqualToString:version]) {
        if (error) *error=HostError(2,@"Phiên bản Bedrock chưa khớp với bộ vẽ của Xyo.");
        return nil;
    }
    for (UIViewController *child in controller.childViewControllers) {
        if ([NSBundle bundleForClass:child.class] == XyoResources()) {
            if (error) *error=HostError(3,@"Màn hình Xyo đang mở.");
            return nil;
        }
    }
    return [[self alloc] initWithGame:controller version:version device:device];
}

- (instancetype)initWithGame:(UIViewController<XyoGameHost> *)game
                     version:(NSString *)version device:(id<MTLDevice>)device {
    if ((self=[super init])) {
        _game=game;
        _gameVersion=[version copy];
        _device=device;
        _menu=XyoCreateGameMenu(self);
        UIView *root=_menu.view;
        XyoSplash *splash=[[XyoSplash alloc] initWithFrame:root.bounds];
        [root addSubview:splash];
        _splash=splash;
        NSNotificationCenter *events=NSNotificationCenter.defaultCenter;
        [events addObserver:self selector:@selector(onActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
        [events addObserver:self selector:@selector(onInactive:) name:UIApplicationWillResignActiveNotification object:nil];
        [self showMenu];
        if (UIApplication.sharedApplication.applicationState==UIApplicationStateActive) [splash resume];
    }
    return self;
}

- (void)onActive:(NSNotification *)note { if (_splash.window) [_splash resume]; }
- (void)onInactive:(NSNotification *)note { [_splash pause]; }

- (void)showMenu {
    UIViewController *game=_game;
    if (!game || _menu.parentViewController) return;
    [game addChildViewController:_menu];
    _menu.view.frame=game.view.bounds;
    _menu.view.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [game.view addSubview:_menu.view];
    [_menu didMoveToParentViewController:game];
    UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,nil);
}

- (void)startFrom:(UIViewController *)controller client:(IRIBedrockClient *)client
       completion:(void (^)(NSError *))finished {
    UIViewController<XyoGameHost> *game=_game;
    if (!game || controller!=_menu || _menu.parentViewController!=game ||
        _menu.presentedViewController || self.renderClient || !client || _splash.superview) {
        finished(HostError(4,@"Chưa thể trả màn hình cho Bedrock."));
        return;
    }
    NSUInteger token=++_session;
    [_menu willMoveToParentViewController:nil];
    [_menu.view removeFromSuperview];
    [_menu removeFromParentViewController];
    _firstFrame=YES;
    self.renderClient=client;
    __weak XyoGameLauncher *weakSelf=self;
    [game xyoLauncher:self playUntilExit:^(NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            XyoGameLauncher *strong=weakSelf;
            if (!strong || strong->_session!=token || strong.renderClient!=client) return;
            strong.renderClient=nil;
            // Check presentation before clearing the state. A successful ZIP import or
            // even a successful command encode does not establish GPU presentation.
            [client.host handle:@{@"method":@"status"} reply:^(NSDictionary *status) {
                NSDictionary *state=status[@"result"];
                NSString *problem=status[@"error"];
                if ([state[@"lastError"] isKindOfClass:NSString.class]) problem=state[@"lastError"];
                if (!problem && [state[@"pendingId"] isKindOfClass:NSString.class])
                    problem=@"Đã chọn shader nhưng chưa xác nhận được khung hình nào của gói trên màn hình.";
                [client.host handle:@{@"method":@"disable"} reply:^(NSDictionary *result) {
                    NSString *reason=problem ?: result[@"error"];
                    [strong showMenu];
                    finished(error ?: (reason ? HostError(5,reason) : nil));
                }];
            }];
        });
    }];
}

- (BOOL)encodeWorld:(IRIBedrockFrame *)frame commands:(id<MTLCommandBuffer>)commands
           drawable:(id<CAMetalDrawable>)drawable error:(NSError **)error {
    if (error) *error=nil;
    IRIBedrockClient *client=self.renderClient;
    if (!client) return NO;
    if (!frame || commands.device!=_device || drawable.texture.device!=_device ||
        commands.status!=MTLCommandBufferStatusNotEnqueued) {
        if (error) *error=HostError(6,@"Dữ liệu khung hình hoặc thiết bị Metal không khớp.");
        return NO;
    }
    if (_firstFrame || _lastDimension!=frame.dimension) frame.resetHistory=YES;
    BOOL encoded=[client encodeFrame:frame commands:commands drawable:drawable error:error];
    if (encoded) {
        _lastDimension=frame.dimension;
        _firstFrame=NO;
    } else {
        _firstFrame=YES;
    }
    return encoded;
}

- (void)shaderStatus:(void (^)(NSDictionary *))reply {
    IRIBedrockClient *client=self.renderClient;
    if (!client) {reply(@{@"inGame":@NO,@"presented":@NO});return;}
    [client.host handle:@{@"method":@"status"} reply:^(NSDictionary *result) {
        NSMutableDictionary *state=[result[@"result"] mutableCopy] ?: [result mutableCopy];
        state[@"inGame"]=@YES;
        reply(state);
    }];
}
@end
