#import "Bedrock.h"

extern uint32_t xyo_bedrock_next(const char *json);
typedef NS_ENUM(uint32_t, XyoStep) {
    XyoInvalid, XyoNoRuntime, XyoMissing, XyoPrepare, XyoLaunch, XyoDisable
};
static NSString *const SelectionKey = @"bedrock.shader.sha256.v1";

#ifndef XYO_EMBEDDED
id<XyoBedrockRuntime> XyoLinkedBedrockRuntime(void) {
    // A separately installed Minecraft app cannot provide this object.
    // Accept an integrated delegate or an already linked game framework.
    id delegate=UIApplication.sharedApplication.delegate;
    if ([delegate conformsToProtocol:@protocol(XyoBedrockRuntime)]) return delegate;
    for (NSBundle *bundle in NSBundle.allFrameworks) {
        if (!bundle.loaded || ![bundle.infoDictionary[@"NSPrincipalClass"] isKindOfClass:NSString.class]) continue;
        Class type=bundle.principalClass;
        if ([type conformsToProtocol:@protocol(XyoBedrockRuntime)]) return [[type alloc] init];
    }
    return nil;
}
#endif

@implementation XyoBedrock {
    __weak UIViewController *_host;
    XyoAction _refresh;
    // An embedded session owns this screen. A standalone screen owns its provider.
#ifdef XYO_EMBEDDED
    __weak id<XyoBedrockRuntime> _runtime;
#else
    id<XyoBedrockRuntime> _runtime;
#endif
    IRIBedrockClient *_client;
    NSArray<NSDictionary *> *_packs;
    NSString *_selected, *_version, *_notice;
    BOOL _busy, _running;
}

- (instancetype)initWithHost:(UIViewController *)host runtime:(id<XyoBedrockRuntime>)runtime
                     refresh:(XyoAction)refresh {
    self=[super init];
    if (self) {
        _host=host;
        _refresh=[refresh copy];
        _runtime=runtime;
        NSURL *url=[XyoResources() URLForResource:@"Bedrock" withExtension:@"plist"];
        _version=[NSDictionary dictionaryWithContentsOfURL:url][@"Version"];
        _selected=[NSUserDefaults.standardUserDefaults stringForKey:SelectionKey];
    }
    return self;
}

- (BOOL)canPlay {
    return _client && _runtime.device && [_version isEqual:_runtime.gameVersion];
}

- (void)readLibrary {
    if (_busy || _running) return;
    if (!_client) {
        id<MTLDevice> device=_runtime.device ?: MTLCreateSystemDefaultDevice();
        if (!device) { _notice=@"Không tìm thấy thiết bị Metal."; _packs=@[]; return; }
        NSURL *root=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory
                                                        inDomains:NSUserDomainMask].firstObject;
        NSURL *dir=[root URLByAppendingPathComponent:@"Bedrock/ShaderPacks" isDirectory:YES];
        _client=[[IRIBedrockClient alloc] initWithDevice:device directory:dir controller:_host];
    }
    _busy=YES;
    [_client.host handle:@{@"method":@"list"} reply:^(NSDictionary *reply) {
        self->_busy=NO;
        if (reply[@"error"]) self->_notice=reply[@"error"];
        NSArray *list=reply[@"result"] ?: @[];
        self->_packs=[list sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b) {
            NSComparisonResult order=[a[@"name"] localizedStandardCompare:b[@"name"]];
            return order == NSOrderedSame ? [a[@"id"] compare:b[@"id"]] : order;
        }];
        self->_refresh();
    }];
}

- (NSDictionary *)selectedPack {
    for (NSDictionary *pack in _packs) if ([pack[@"id"] isEqual:_selected]) return pack;
    return nil;
}

- (void)select:(NSDictionary *)pack {
    _selected=[pack[@"id"] copy];
    if (_selected) [NSUserDefaults.standardUserDefaults setObject:_selected forKey:SelectionKey];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:SelectionKey];
    _notice=nil;
    _refresh();
}

- (void)importZIP {
    if (_busy || _running || !_client) return;
    _busy=YES;
    _notice=@"Chọn ZIP trong Tệp. Xyo sẽ kiểm tra và biên dịch bằng Metal.";
    _refresh();
    [_client.host handle:@{@"method":@"importZip"} reply:^(NSDictionary *reply) {
        self->_busy=NO;
        self->_notice=reply[@"error"];
        id pack=reply[@"result"];
        if ([pack isKindOfClass:NSDictionary.class]) {
            [self select:pack];
            self->_notice=@"Đã nhập và chọn gói cho lần chơi tiếp theo.";
        }
        [self readLibrary];
    }];
}

- (void)stopWithMessage:(NSString *)message {
    _busy=NO;
    _running=NO;
    _notice=message;
    _refresh();
}

- (void)advance:(BOOL)prepared {
    [_client.host handle:@{@"method":@"status"} reply:^(NSDictionary *reply) {
        if (reply[@"error"]) { [self stopWithMessage:reply[@"error"]]; return; }
        NSMutableDictionary *state=[reply[@"result"] mutableCopy];
        state[@"runtime"]=@([self canPlay]);
        state[@"selected"]=self->_selected ?: NSNull.null;
        state[@"available"]=[self->_packs valueForKey:@"id"] ?: @[];
        NSData *bytes=[NSJSONSerialization dataWithJSONObject:state options:0 error:nil];
        NSString *json=[[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding];
        XyoStep step=xyo_bedrock_next(json.UTF8String);
        switch(step) {
            case XyoInvalid:
                [self stopWithMessage:@"Không đọc được lựa chọn. Hãy chọn lại gói shader."];
                break;
            case XyoNoRuntime:
                [self stopWithMessage:@"Chưa có bộ chạy Bedrock tương thích trong Xyo."];
                break;
            case XyoMissing:
                [self stopWithMessage:@"Gói đã chọn không còn trong thư viện. Hãy nhập lại ZIP."];
                break;
            case XyoPrepare:
            case XyoDisable: {
                if (prepared) { [self stopWithMessage:@"Bộ vẽ chưa nhận lựa chọn shader."]; return; }
                NSDictionary *request = step==XyoDisable ? @{@"method":@"disable"} :
                    @{@"method":@"apply",@"id":self->_selected};
                [self->_client.host handle:request reply:^(NSDictionary *result) {
                    if (result[@"error"]) [self stopWithMessage:result[@"error"]];
                    else [self advance:YES];
                }];
                break;
            }
            case XyoLaunch:
                if (![self canPlay]) {
                    [self stopWithMessage:@"Phiên Bedrock đã đóng."];
                    break;
                }
                self->_running=YES;
                [self->_runtime startFrom:self->_host client:self->_client completion:^(NSError *error) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        [self stopWithMessage:error.localizedDescription];
                        [self readLibrary];
                    });
                }];
                break;
        }
    }];
}

- (void)play {
    if (_busy || _running || ![self canPlay]) return;
    _busy=YES;
    _notice=@"Đang chuẩn bị Bedrock…";
    _refresh();
    [self advance:NO];
}

- (void)populate:(UIStackView *)stack {
    if (!_packs && !_busy) [self readLibrary];
    __weak XyoBedrock *weak=self;
    UITraitCollection *traits=_host.traitCollection;
    BOOL ready=[self canPlay];
    NSDictionary *chosen=[self selectedPack];
    NSString *label=chosen[@"name"] ?: (_selected ? @"Không tìm thấy ZIP đã chọn" : @"Tắt shader");
    NSString *build=[NSString stringWithFormat:@"Bedrock iOS %@  ·  %@",_version ?: @"",label];
    [stack addArrangedSubview:XyoLabel(build,YES)];
    UIStackView *actions=[[UIStackView alloc] init];
    actions.spacing=10;
    actions.distribution=UIStackViewDistributionFillEqually;
    UIButton *play=XyoButton(@"Chơi Bedrock",nil,XyoIcon(@"play",21,traits),^{[weak play];});
    play.enabled=ready && !_busy && (!_selected || chosen);
    [actions addArrangedSubview:play];
    UIButton *add=XyoButton(@"Nhập ZIP shader",nil,XyoIcon(@"plus-circle",21,traits),^{[weak importZIP];});
    add.enabled=_client && !_busy;
    UIButtonConfiguration *cfg=(ready ? play : add).configuration;
    cfg.background.backgroundColor=[UIColor colorWithRed:.95 green:.75 blue:.68 alpha:1];
    cfg.baseForegroundColor=[UIColor colorWithWhite:.13 alpha:1];
    (ready ? play : add).configuration=cfg;
    [actions addArrangedSubview:add];
    [stack addArrangedSubview:actions];
    if (!ready) [stack addArrangedSubview:XyoLabel(@"Xyo chưa có bộ chạy Bedrock. Bạn có thể nhập và chọn shader trước.",NO)];
    if (_notice.length) [stack addArrangedSubview:XyoLabel(_notice,NO)];
    [stack addArrangedSubview:XyoLabel(@"Shader Pack",YES)];
    UIButton *off=XyoButton(@"Tắt shader",nil,XyoIcon(_selected ? @"minus-circle" : @"check-circle",22,traits),
                            ^{[weak select:nil];});
    off.enabled=!_busy;
    if (!_selected) off.accessibilityTraits|=UIAccessibilityTraitSelected;
    [stack addArrangedSubview:off];
    for (NSDictionary *pack in _packs) {
        BOOL selected=[_selected isEqual:pack[@"id"]];
        NSString *shortID=[pack[@"id"] substringToIndex:8];
        NSString *detail=selected ? @"Đã chọn" : @"Chọn khi khởi chạy";
        detail=[NSString stringWithFormat:@"%@  ·  %@",detail,shortID];
        UIButton *button=XyoButton(pack[@"name"],detail,XyoIcon(selected?@"check-circle":@"sparkle",22,traits),
                                   ^{[weak select:pack];});
        button.enabled=!_busy;
        if (selected) button.accessibilityTraits|=UIAccessibilityTraitSelected;
        [stack addArrangedSubview:button];
    }
    if (!_busy) [stack addArrangedSubview:XyoButton(@"Đọc lại thư viện",@"Documents/Bedrock/ShaderPacks",
        XyoIcon(@"stack",20,traits),^{[weak readLibrary];})];
}
@end
