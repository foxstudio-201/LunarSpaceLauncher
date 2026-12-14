#import "Workspace.h"
#ifdef XYO_JAVA
#include <dlfcn.h>
@interface XyoWorkspace (DeviceReview)
- (void)editInstance:(NSDictionary *)inst;
- (void)settings:(BOOL)controls;
- (BOOL)checkEmptyInstanceRemoval;
@end
#import "java/JavaVM.h"
#endif
#ifdef XYO_BEDROCK
#import "Bedrock.h"
#endif
#import <QuartzCore/QuartzCore.h>

static UIColor *Tone(unsigned hex) {
    return [UIColor colorWithRed:((hex >> 16) & 255)/255.0 green:((hex >> 8) & 255)/255.0 blue:(hex & 255)/255.0 alpha:1];
}
static UILabel *Text(NSString *value, CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = [UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:size weight:weight]];
    label.adjustsFontForContentSizeCategory = YES;
    label.numberOfLines = 0;
    label.text = value;
    label.textColor = color;
    return label;
}
static UIStackView *Column(CGFloat gap) {
    UIStackView *v = [UIStackView new];
    v.axis = UILayoutConstraintAxisVertical; v.spacing = gap;
    return v;
}
static void Inset(UIView *child, UIView *parent, CGFloat margin) {
    child.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [child.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:margin],
        [child.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:-margin],
        [child.topAnchor constraintEqualToAnchor:parent.topAnchor constant:margin],
        [child.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:-margin]
    ]];
}
static void Surface(UIView *v) {
    v.backgroundColor = Tone(0x20242A);
    v.layer.cornerRadius = 16; v.layer.cornerCurve = kCACornerCurveContinuous;
    v.layer.borderWidth = 1; v.layer.borderColor = Tone(0x343A41).CGColor;
}

@interface XyoLandscape : UIView @end
@implementation XyoLandscape {
    CAGradientLayer *_veil, *_sky;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])){
        self.userInteractionEnabled=NO;
        self.clipsToBounds=YES;
        UIImageView *scene=[[UIImageView alloc] initWithImage:XyoImage(@"sakura-valley.jpg")];
        scene.contentMode=UIViewContentModeScaleAspectFill;
        scene.frame=self.bounds;
        scene.autoresizingMask=UIViewAutoresizingFlexibleHeight|UIViewAutoresizingFlexibleWidth;
        [self addSubview:scene];
        UIColor *ink=Tone(0x101224);
        _veil=[CAGradientLayer layer];
        _veil.startPoint=CGPointMake(0,0.5);_veil.endPoint=CGPointMake(1,0.5);
        _veil.colors=@[(id)[ink colorWithAlphaComponent:.72].CGColor,(id)[ink colorWithAlphaComponent:.39].CGColor,(id)[ink colorWithAlphaComponent:.02].CGColor];
        _veil.locations=@[@0,@.39,@.83];
        [self.layer addSublayer:_veil];
        _sky=[CAGradientLayer layer];
        _sky.colors=@[(id)[ink colorWithAlphaComponent:.49].CGColor,(id)[ink colorWithAlphaComponent:0].CGColor,(id)[ink colorWithAlphaComponent:.13].CGColor,(id)[ink colorWithAlphaComponent:.65].CGColor];
        _sky.locations=@[@0,@.32,@.6,@1];
        [self.layer addSublayer:_sky];
    }
    return self;
}
- (void)layoutSubviews{[super layoutSubviews];_veil.frame=self.bounds;_sky.frame=self.bounds;}
@end

// Both lines clip at fixed boundaries. Only overflowing text receives a trailing fade.
@interface XyoFadeLabel : UILabel
@end
@implementation XyoFadeLabel {
    CAGradientLayer *_fade;
}
- (void)setText:(NSString *)text { [super setText:text];[self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width=self.bounds.size.width;
    BOOL overflow=width>0 && [self.text sizeWithAttributes:@{NSFontAttributeName:self.font}].width>width;
    [CATransaction begin];[CATransaction setDisableActions:YES];
    if(overflow){
        if(!_fade){
            _fade=[CAGradientLayer layer];
            _fade.startPoint=CGPointMake(0,.5);_fade.endPoint=CGPointMake(1,.5);
            _fade.colors=@[(id)UIColor.blackColor.CGColor,(id)UIColor.blackColor.CGColor,(id)UIColor.clearColor.CGColor];
        }
        _fade.frame=self.bounds;
        _fade.locations=@[@0,@(MAX(0,1.0-26.0/width)),@1];self.layer.mask=_fade;
    }else self.layer.mask=nil;
    [CATransaction commit];
}
@end

@interface XyoTransferBar : UIView
@property(nonatomic,copy) XyoAction command, dismiss;
- (void)stage:(NSString *)label detail:(NSString *)detail fraction:(double)fraction metrics:(XyoTransferMetrics)metrics pause:(XyoAction)pause;
@end
@implementation XyoTransferBar {
    XyoFadeLabel *_stage,*_detail;
    UILabel *_percent,*_done,*_count,*_bytes,*_size,*_fileSlash,*_sizeSlash;
    UIProgressView *_meter;
    UIButton *_button;
}
- (UILabel *)number:(CGFloat)size alignment:(NSTextAlignment)align {
    UILabel *v=[UILabel new];v.font=[UIFont monospacedDigitSystemFontOfSize:size weight:UIFontWeightMedium];
    v.textAlignment=align;v.textColor=Tone(0xD4D8E5);v.numberOfLines=1;v.lineBreakMode=NSLineBreakByClipping;
    [self addSubview:v];return v;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])){
        self.hidden=YES;self.translatesAutoresizingMaskIntoConstraints=NO;
        [self.heightAnchor constraintEqualToConstant:66].active=YES;
        self.layer.cornerRadius=18;self.layer.cornerCurve=kCACornerCurveContinuous;
        self.backgroundColor=[Tone(0x202432) colorWithAlphaComponent:.98];
        self.layer.borderWidth=.8;self.layer.borderColor=[UIColor.whiteColor colorWithAlphaComponent:.17].CGColor;
        self.layer.shadowOpacity=.35;self.layer.shadowRadius=10;self.layer.shadowOffset=CGSizeMake(0,3);
        _stage=[XyoFadeLabel new];_detail=[XyoFadeLabel new];
        _stage.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];_stage.textColor=UIColor.whiteColor;
        _detail.font=[UIFont systemFontOfSize:12 weight:UIFontWeightRegular];_detail.textColor=Tone(0xD4D8E5);
        for(UILabel *v in @[_stage,_detail]){
            v.numberOfLines=1;v.lineBreakMode=NSLineBreakByClipping;v.clipsToBounds=YES;[self addSubview:v];
        }
        _percent=[self number:16 alignment:NSTextAlignmentRight];_percent.textColor=Tone(0xA0EEE1);
        _done=[self number:12 alignment:NSTextAlignmentRight];_count=[self number:12 alignment:NSTextAlignmentLeft];
        _fileSlash=[self number:12 alignment:NSTextAlignmentCenter];
        _bytes=[self number:12 alignment:NSTextAlignmentRight];_size=[self number:12 alignment:NSTextAlignmentLeft];
        _sizeSlash=[self number:12 alignment:NSTextAlignmentCenter];
        _meter=[[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
        _meter.trackTintColor=Tone(0x454A5B);_meter.progressTintColor=Tone(0x8EE9D8);[self addSubview:_meter];
        _button=[UIButton buttonWithType:UIButtonTypeSystem];_button.tintColor=UIColor.whiteColor;
        _button.titleLabel.font=[UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        [_button addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_button];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    // No intrinsic text width affects geometry, including when a digit is added.
    CGFloat w=floor(self.bounds.size.width),button=w-87,percent=button-63;
    CGFloat slash=percent-94;
    CGFloat textEnd=_fileSlash.hidden?percent-6:slash-68;
    _stage.frame=CGRectMake(14,8,MAX(0,textEnd-14),19);
    _detail.frame=CGRectMake(14,29,MAX(0,textEnd-14),17);
    _done.frame=CGRectMake(slash-60,8,54,19);
    _fileSlash.frame=CGRectMake(slash-6,8,12,19);
    _count.frame=CGRectMake(slash+6,8,78,19);
    _bytes.frame=CGRectMake(slash-60,29,54,17);
    _sizeSlash.frame=CGRectMake(slash-6,29,12,17);
    _size.frame=CGRectMake(slash+6,29,78,17);
    _percent.frame=CGRectMake(percent,12,52,32);
    _button.frame=CGRectMake(button,7,81,51);
    _meter.frame=CGRectMake(14,52,MAX(0,button-22),4);
}
- (void)tapped{if(self.command)self.command();else if(self.dismiss)self.dismiss();}
- (void)stage:(NSString *)label detail:(NSString *)detail fraction:(double)fraction metrics:(XyoTransferMetrics)m pause:(XyoAction)pause{
    self.hidden=label.length==0;self.command=pause;
    _stage.text=label;_detail.text=detail;
    _percent.text=fraction<0?@"":[NSString stringWithFormat:@"%ld%%",(long)floor(MIN(fraction,1)*100)];
    _meter.hidden=fraction<0;
    [_meter setProgress:(float)MAX(0,MIN(fraction,1)) animated:NO];
    _meter.accessibilityLabel=label;
    _fileSlash.hidden=_done.hidden=_count.hidden=!m.count;
    _sizeSlash.hidden=_bytes.hidden=_size.hidden=m.total<=0;
    _fileSlash.text=_sizeSlash.text=@"/";
    _done.text=[NSString stringWithFormat:@"%lu",(unsigned long)m.done];
    _count.text=[NSString stringWithFormat:@"%lu tệp",(unsigned long)m.count];
    double unit=m.total>=10000000000LL?1e9:1e6;
    _bytes.text=[NSString stringWithFormat:@"%.1f",m.bytes/unit];
    _size.text=[NSString stringWithFormat:@"%.1f %@",m.total/unit,unit==1e9?@"GB":@"MB"];
    NSString *title=pause?@"Tạm dừng":@"Đóng";
    [_button setTitle:title forState:UIControlStateNormal];
    _button.accessibilityLabel=title;[self setNeedsLayout];
}
@end

@interface XyoController : UIViewController
#ifdef XYO_EMBEDDED
@property(nonatomic,weak) id<XyoBedrockRuntime> gameSession;
#endif
- (void)element:(XyoKind)kind action:(uint32_t)action title:(NSString *)title detail:(NSString *)detail icon:(NSString *)icon;
@end

static void Visit(void *context, uint32_t kind, uint32_t action, const char *title, const char *detail, const char *icon) {
    [(__bridge XyoController *)context element:(XyoKind)kind action:action title:@(title) detail:@(detail) icon:@(icon)];
}

@implementation XyoController {
    XyoState _state;
    XyoRail *_rail;
    XyoInstanceDock *_dock;
#ifdef XYO_BEDROCK
    XyoBedrock *_bedrock;
#endif
    XyoAccountMenu *_accountMenu;
    UIScrollView *_scroll;
    UIStackView *_content;
    UIStackView *_header;
    XyoWorkspace *_workspace;
    UILabel *_heading;
    NSLayoutConstraint *_railHeight, *_heroHeight;
    UIView *_hero;
    XyoLandscape *_art;
    XyoTransferBar *_transfer;
    UIStackView *_brand;
}
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
- (UIInterfaceOrientation)preferredInterfaceOrientationForPresentation { return UIInterfaceOrientationLandscapeRight; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = Tone(0x121619);
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    _state = xyo_start((uint32_t)[defaults integerForKey:@"release"],(uint32_t)[defaults integerForKey:@"bookmarks"],[defaults boolForKey:@"reduceMotion"]);

    _art=[[XyoLandscape alloc] initWithFrame:self.view.bounds];
    _art.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_art];
    _rail = [XyoRail new]; _rail.translatesAutoresizingMaskIntoConstraints = NO;
    __weak XyoController *weakSelf = self;
    _workspace = [XyoWorkspace new]; _workspace.host = self;
    _workspace.refresh = ^{ [weakSelf render:NO]; };
#ifdef XYO_BEDROCK
#ifdef XYO_EMBEDDED
    id<XyoBedrockRuntime> runtime = self.gameSession;
    _state = xyo_activate(_state, XyoPageBedrock);
#else
    id<XyoBedrockRuntime> runtime = XyoLinkedBedrockRuntime();
#endif
    _bedrock = [[XyoBedrock alloc] initWithHost:self runtime:runtime refresh:^{
        XyoController *s=weakSelf;
        if (s && s->_state.page==XyoPageBedrock) [s render:NO];
    }];
#endif
    _workspace.navigate = ^(uint32_t page){ [weakSelf activate:page]; };
    _rail.onSelect = ^(NSInteger i){
        XyoController *s = weakSelf;
        if (!s) return;
        [s->_accountMenu closeMenuReturningFocus:NO];
        [s activate:(uint32_t)i];
    };
    [self.view addSubview:_rail];

    _scroll = [UIScrollView new]; _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scroll.showsVerticalScrollIndicator = NO;
    [self.view addSubview:_scroll];
    _content = Column(13); _content.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_content];
    UIImageView *logo = [[UIImageView alloc] initWithImage:XyoImage(@"xyostudio.png")];
    logo.contentMode = UIViewContentModeScaleAspectFit;
    logo.layer.cornerRadius = 9; logo.clipsToBounds = YES;
    [NSLayoutConstraint activateConstraints:@[
        [logo.widthAnchor constraintEqualToConstant:34],
        [logo.heightAnchor constraintEqualToConstant:34]
    ]];
    _heading = Text(@"", 24, UIFontWeightBold, Tone(0xF4F4EF));
    _heading.accessibilityTraits = UIAccessibilityTraitHeader;
    _header = [[UIStackView alloc] initWithArrangedSubviews:@[logo, _heading]];
    _header.alignment = UIStackViewAlignmentCenter;
    _header.spacing = 10;
    _header.layoutMargins = UIEdgeInsetsMake(0, 0, 0, 58);
    _header.layoutMarginsRelativeArrangement = YES;
    [_content addArrangedSubview:_header];
    [_content setCustomSpacing:14 afterView:_header];

    UIImageView *brandIcon=[[UIImageView alloc] initWithImage:XyoImage(@"xyostudio.png")];
    brandIcon.clipsToBounds=YES;brandIcon.layer.cornerRadius=10;
    [brandIcon.widthAnchor constraintEqualToConstant:36].active=YES;
    [brandIcon.heightAnchor constraintEqualToConstant:36].active=YES;
    UILabel *brandName=Text(@"Xyo Launcher",23,UIFontWeightBold,UIColor.whiteColor);
    _brand=[[UIStackView alloc] initWithArrangedSubviews:@[brandIcon,brandName]];
    _brand.alignment=UIStackViewAlignmentCenter;_brand.spacing=10;_brand.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:_brand];
    _dock = [XyoInstanceDock new];
    _dock.translatesAutoresizingMaskIntoConstraints = NO;
    _dock.onSelectInstance = ^(NSDictionary *inst){
        XyoController *s = weakSelf;
        if (!s) return;
        [s->_accountMenu closeMenuReturningFocus:NO];
        s->_workspace.selectedInstance = inst;
        [s->_workspace prepareSelection:inst];
        if(s->_state.page==XyoPageInstanceLog)[s render:NO];else [s activate:XyoPageInstanceLog];
    };
    _dock.onCreateInstance = ^{
        XyoController *s = weakSelf;
        if (!s) return;
        [s->_accountMenu closeMenuReturningFocus:NO];
        [s->_workspace newInstance];
    };
    _dock.onExpandRequest = ^{
        XyoController *s = weakSelf;
        if (!s) return;
        [s->_accountMenu closeMenuReturningFocus:NO];
        [s activate:XyoPageVersions];
    };
    [self.view addSubview:_dock];

    _accountMenu = [XyoAccountMenu new];
    _accountMenu.translatesAutoresizingMaskIntoConstraints = NO;
    _accountMenu.onAccounts = ^{ [weakSelf activate:XyoPageAccounts]; };
    _accountMenu.onSettings = ^{ [weakSelf activate:XyoPageSettings]; };
    _accountMenu.onHelp = ^{ XyoController *s = weakSelf; if (s) [s->_workspace showHelp]; };
    _accountMenu.onLogout = ^{ XyoController *s = weakSelf; if (s) [s->_workspace logoutActiveAccount]; };
    _transfer=[XyoTransferBar new];
    [self.view addSubview:_transfer];
    _transfer.dismiss=^{
        XyoController *c=weakSelf;if(c)c->_workspace.transfer(nil,nil,-1,(XyoTransferMetrics){0},nil);
    };
    __block unsigned int samples=0;
    _workspace.transfer=^(NSString *name,NSString *detail,double fraction,XyoTransferMetrics metrics,XyoAction pause){
        XyoController *c=weakSelf;if(!c)return;
        [c->_transfer stage:name detail:detail fraction:fraction metrics:metrics pause:pause];
        BOOL collapse=!c->_transfer.hidden || c->_state.page!=XyoPageHome;
        if(c->_dock.collapsed!=collapse)[c->_dock setCollapsed:collapse animated:NO];
#ifdef XYO_JAVA
        if(metrics.count>1000 && c->_state.page==XyoPageInstanceLog && samples<2 &&
           [NSProcessInfo.processInfo.arguments containsObject:@"-XyoReviewUI"] &&
           ((samples==0 && metrics.done>12) || (samples==1 && detail.length>55 && metrics.done>500))){
            NSString *sample=samples++?@"progress-long":@"progress";
            dispatch_async(dispatch_get_main_queue(),^{[weakSelf captureLauncher:sample];});
        }
#endif
    };
    [self.view addSubview:_accountMenu];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide, *area = _scroll.contentLayoutGuide;
    _railHeight = [_rail.heightAnchor constraintEqualToConstant:350];
    [NSLayoutConstraint activateConstraints:@[
        [_brand.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [_brand.topAnchor constraintEqualToAnchor:safe.topAnchor constant:14],
        [_brand.trailingAnchor constraintLessThanOrEqualToAnchor:safe.trailingAnchor constant:-68],
        [_transfer.leadingAnchor constraintEqualToAnchor:_scroll.leadingAnchor],
        [_transfer.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-78],
        [_transfer.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-9],
        [_rail.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:5],
        [_rail.widthAnchor constraintEqualToConstant:106], _railHeight,
        [_rail.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],

        [_scroll.leadingAnchor constraintEqualToAnchor:_rail.trailingAnchor constant:7],
        [_scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-14],
        [_scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],

        [_content.leadingAnchor constraintEqualToAnchor:area.leadingAnchor],
        [_content.trailingAnchor constraintEqualToAnchor:area.trailingAnchor],
        [_content.topAnchor constraintEqualToAnchor:area.topAnchor constant:14],
        [_content.bottomAnchor constraintEqualToAnchor:area.bottomAnchor constant:-76],
        [_content.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor],

        [_dock.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-14],
        [_dock.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-10],
        [_dock.leadingAnchor constraintEqualToAnchor:_rail.trailingAnchor constant:12],

        [_accountMenu.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_accountMenu.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_accountMenu.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [_accountMenu.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    [self render:NO];
#ifdef XYO_JAVA
    NSArray *args=NSProcessInfo.processInfo.arguments;
    BOOL review=[args containsObject:@"-XyoReviewUI"];
    if(review){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,7*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            XyoController *s=weakSelf;if(!s)return;
            [s captureLauncher:@"home"];
            [s activate:XyoPageVersions];
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,8*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            XyoController *s=weakSelf;if(!s)return;
            [s captureLauncher:@"instances"];
            s->_workspace.selectedInstance=s->_workspace.homeInstance;
            [s activate:XyoPageInstanceMods];
        });
        NSArray *pages=@[@(XyoPageInstanceShaders),@(XyoPageInstanceResourcepacks),@(XyoPageInstanceLog)];
        NSArray *names=@[@"mods",@"shaders",@"packs"];
        for(NSUInteger i=0;i<pages.count;i++){
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(9+i)*NSEC_PER_SEC),dispatch_get_main_queue(),^{
                XyoController *s=weakSelf;if(!s)return;
                [s captureLauncher:names[i]];
                [s activate:[pages[i] unsignedIntValue]];
            });
        }
    }
    if(review && [args containsObject:@"-XyoReviewSettings"] && ![args containsObject:@"-XyoPlayTest"]){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,12*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            XyoController *s=weakSelf;if(!s)return;
            [s captureLauncher:@"console-empty"];
            BOOL removed=[s->_workspace checkEmptyInstanceRemoval];
            [s activate:XyoPageSettings];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
                @autoreleasepool {
                    setenv("GALLIUM_DRIVER","softpipe",1);
                    NSString *path=[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"libglfw.dylib"];
                    void *library=dlopen(path.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
                    const char *(*probe)(void)=library?(void *)dlsym(library,"XyoCheckContext"):NULL;
                    NSString *out=[NSString stringWithFormat:@"removed=%d %@",removed,probe?@(probe()):@"Unavailable"];
                    NSURL *docs=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
                    [out writeToURL:[docs URLByAppendingPathComponent:@"XyoUITest/review.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
                }
            });
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,13*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            XyoController *s=weakSelf;if(!s || s.presentedViewController)return;
            [s captureLauncher:@"graphics"];
            if(s->_workspace.homeInstance)[s->_workspace editInstance:s->_workspace.homeInstance];
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,14*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            XyoController *s=weakSelf;if(!s)return;
            if(![NSStringFromClass(s.presentedViewController.class) isEqual:@"XyoModalCard"])return;
            [s captureLauncher:@"memory"];
            [s dismissViewControllerAnimated:NO completion:^{[s->_workspace settings:YES];}];
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,16*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            XyoController *s=weakSelf;if(!s)return;
            if(![NSStringFromClass(s.presentedViewController.class) isEqual:@"XyoModalCard"])return;
            [s captureLauncher:@"controls"];
            [s dismissViewControllerAnimated:NO completion:^{[s activate:XyoPageHome];}];
        });
    }
    if([args containsObject:@"-XyoLayoutReview"] && !review && ![args containsObject:@"-XyoPlayTest"]){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,7*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            extern void XyoManageLayouts(UIViewController *host);
            XyoController *s=weakSelf;if(!s || s.presentedViewController)return;
            [s activate:XyoPageSettings];XyoManageLayouts(s);
        });
    }
    if([args containsObject:@"-XyoPlayTest"]){
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,([args containsObject:@"-XyoDebugWindow"]?75:review?12:7)*NSEC_PER_SEC),dispatch_get_main_queue(),^{
            XyoController *s=weakSelf;
            if(!s || !s->_workspace.homeInstance)return;
            NSDictionary *profile=s->_workspace.account;
            BOOL offlineTest=[args containsObject:@"-XyoOfflineTest"];
            if(offlineTest?[profile[@"type"] isEqual:@"offline"]:!profile)
                [s->_workspace play:s->_workspace.homeInstance];
        });
    }
#endif
}
#ifdef XYO_JAVA
- (void)captureLauncher:(NSString *)name {
    if(self.view.window.windowScene.activationState!=UISceneActivationStateForegroundActive)return;
    UIView *target=self.view;
    if(self.presentedViewController){
        if(![NSStringFromClass(self.presentedViewController.class) isEqual:@"XyoModalCard"] ||
           !([name isEqual:@"memory"] || [name isEqual:@"controls"]))return;
        target=self.view.window;
    }
    if(![NSProcessInfo.processInfo.arguments containsObject:@"-XyoReviewUI"])return;
    if(self->_accountMenu.isOpen)return;
    [self.view layoutIfNeeded];
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:self.view.bounds.size];
    NSData *png=[renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context){
        [target drawViewHierarchyInRect:target.bounds afterScreenUpdates:YES];
    }];
    NSURL *docs=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *folder=[docs URLByAppendingPathComponent:@"XyoUITest" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    [png writeToURL:[folder URLByAppendingPathComponent:[name stringByAppendingString:@".png"]] atomically:YES];
}
#endif
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat h = self.view.safeAreaLayoutGuide.layoutFrame.size.height;
    NSUInteger count = MAX((NSUInteger)2, _rail.tabActions.count);
    CGFloat desired = count <= 2 ? 168 : MIN(350, MAX(246, h - 12));
    _railHeight.constant = MIN(desired, MAX(148, h - 12));
    _heroHeight.constant = MAX(184, h - 86);
}
- (void)activate:(uint32_t)action {
    XyoState old = _state;
    _state = xyo_activate(_state, action);
    if (!memcmp(&old, &_state, sizeof(old))) return;
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setInteger:_state.release forKey:@"release"];
    [d setInteger:_state.bookmarks forKey:@"bookmarks"];
    [d setBool:_state.reduced_motion forKey:@"reduceMotion"];
    BOOL pageChanged = _state.page != old.page;
    if (pageChanged) [_scroll setContentOffset:CGPointZero animated:NO];
    [self render:pageChanged];
    UIAccessibilityPostNotification(pageChanged ? UIAccessibilityScreenChangedNotification : UIAccessibilityLayoutChangedNotification, pageChanged ? _heading : nil);
}
- (void)render:(BOOL)animate {
    for (UIView *v in _content.arrangedSubviews.copy) {
        if (v != _header) [v removeFromSuperview];
    }
    _hero = nil; _heroHeight = nil;
    BOOL home=(_state.page==XyoPageHome);
    _art.hidden=!home;_brand.hidden=!home;
    if(home)[_header removeFromSuperview];
    else if(!_header.superview){
        [_content insertArrangedSubview:_header atIndex:0];
        [_content setCustomSpacing:14 afterView:_header];
    }
    _scroll.alwaysBounceVertical=!home;
    _scroll.showsVerticalScrollIndicator=!home;
    [_rail beginTabs];
    xyo_render(_state, (__bridge void *)self, Visit);
    BOOL reduce = _state.reduced_motion != 0;
    [_rail commitTabsSelecting:_state.page animated:animate && !reduce];

    _accountMenu.reduceMotion = reduce;
    NSDictionary *acct = _workspace.account;
    [_accountMenu updateAccountName:acct[@"name"]
                           subtitle:acct ? [_workspace providerName:acct[@"type"]] : nil
                           provider:acct[@"type"]
                           loggedIn:acct != nil];

    _dock.reduceMotion = reduce;
    _dock.hidden = _state.page == XyoPageBedrock || _state.page == XyoPageVersions;
    if (!_dock.hidden) {
        NSArray<NSDictionary *> *instances = _workspace.allInstances;
        NSString *activeID = _workspace.selectedInstance[@"id"] ?: _workspace.homeInstance[@"id"];
        [_dock reloadInstances:instances activeID:activeID];
    }
    BOOL shouldCollapse = (!_transfer.hidden || _state.page != XyoPageHome);
    [_dock setCollapsed:shouldCollapse animated:animate];

    [self.view setNeedsLayout];
}
- (void)element:(XyoKind)kind action:(uint32_t)action title:(NSString *)title detail:(NSString *)detail icon:(NSString *)icon {
    UIStackView *stack = _content;
    switch (kind) {
    case XyoTab:
        [_rail addTab:action label:title symbol:icon]; break;
    case XyoHeading: {
        NSString *displayTitle = title;
        if (action >= XyoPageInstanceLog && _workspace.selectedInstance[@"name"]) {
            displayTitle = [NSString stringWithFormat:@"%@ · %@", _workspace.selectedInstance[@"name"], title];
        }
        _heading.text = displayTitle;
        break;
    }
    case XyoHero: {
        NSDictionary *row=_workspace.homeInstance;
        __weak XyoWorkspace *weak=_workspace;
        UIButtonConfiguration *cfg=UIButtonConfiguration.filledButtonConfiguration;
        cfg.title=row?_workspace.playTitle:@"Tạo instance";
        cfg.image=XyoIcon(row?@"play":@"plus-circle",22,self.traitCollection);
        cfg.imagePadding=10;cfg.contentInsets=NSDirectionalEdgeInsetsMake(14,29,14,29);
        cfg.baseBackgroundColor=Tone(0xFFCAAE);cfg.baseForegroundColor=Tone(0x241C27);
        cfg.cornerStyle=UIButtonConfigurationCornerStyleLarge;
        UIButton *play=[UIButton buttonWithConfiguration:cfg primaryAction:[UIAction actionWithHandler:^(UIAction *a){[weak play:row];}]];
        [play.widthAnchor constraintGreaterThanOrEqualToConstant:152].active=YES;
        [play.heightAnchor constraintGreaterThanOrEqualToConstant:50].active=YES;
        NSString *name=row[@"name"]?:@"Minecraft";
        UILabel *titleLabel=Text(name,43,UIFontWeightHeavy,UIColor.whiteColor);
        titleLabel.numberOfLines=1;titleLabel.adjustsFontSizeToFitWidth=YES;titleLabel.minimumScaleFactor=.6;
        titleLabel.layer.shadowColor=UIColor.blackColor.CGColor;titleLabel.layer.shadowRadius=9;
        titleLabel.layer.shadowOffset=CGSizeMake(0,2);titleLabel.layer.shadowOpacity=.6;
        NSString *version=row && ![name isEqual:row[@"version"]]?[NSString stringWithFormat:@"  ·  %@",row[@"version"]]:@"";
        NSString *sub=[NSString stringWithFormat:@"Java Edition%@  ·  %@",version,_workspace.playProfileLabel];
        UILabel *detailText=Text(sub,16,UIFontWeightSemibold,Tone(0xFFF6F2));
        detailText.adjustsFontSizeToFitWidth=YES;detailText.minimumScaleFactor=.72;detailText.lineBreakMode=NSLineBreakByTruncatingMiddle;
        UIStackView *caption=Column(4);
        [caption addArrangedSubview:titleLabel];[caption addArrangedSubview:detailText];[caption addArrangedSubview:play];
        [caption setCustomSpacing:18 afterView:detailText];
        caption.alignment=UIStackViewAlignmentLeading;
        _hero=[UIView new];[_hero addSubview:caption];caption.translatesAutoresizingMaskIntoConstraints=NO;
        [NSLayoutConstraint activateConstraints:@[
            [caption.leadingAnchor constraintEqualToAnchor:_hero.leadingAnchor constant:12],
            [caption.trailingAnchor constraintLessThanOrEqualToAnchor:_hero.trailingAnchor constant:-8],
            [caption.centerYAnchor constraintEqualToAnchor:_hero.centerYAnchor constant:8],
            [caption.topAnchor constraintGreaterThanOrEqualToAnchor:_hero.topAnchor],
            [caption.bottomAnchor constraintLessThanOrEqualToAnchor:_hero.bottomAnchor]
        ]];
        [stack addArrangedSubview:_hero];_heroHeight=[_hero.heightAnchor constraintEqualToConstant:240];
        _heroHeight.priority=UILayoutPriorityDefaultHigh;_heroHeight.active=YES;break;
    }
    case XyoPanel:
#ifdef XYO_BEDROCK
        if (action == XyoPageBedrock) { [_bedrock populate:stack]; break; }
#endif
        [_workspace populate:action stack:stack]; break;
    case XyoSection: {
        UILabel *section = Text(title, 18, UIFontWeightSemibold, Tone(0xF2F2ED));
        section.accessibilityTraits = UIAccessibilityTraitHeader; [stack addArrangedSubview:section];
        break;
    }
    case XyoRow:
    case XyoPrimary: {
        BOOL primary = kind == XyoPrimary;
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *cfg = UIButtonConfiguration.plainButtonConfiguration;
        cfg.title = title; cfg.subtitle = detail.length ? detail : nil;
        cfg.titleAlignment = UIButtonConfigurationTitleAlignmentLeading;
        cfg.titleLineBreakMode = NSLineBreakByWordWrapping;
        cfg.subtitleLineBreakMode = NSLineBreakByWordWrapping;
        cfg.titlePadding = 3;
        cfg.image = XyoIcon(icon, 24, self.traitCollection);
        cfg.imagePadding = 11;
        cfg.contentInsets = NSDirectionalEdgeInsetsMake(11, 14, 11, 14);
        cfg.baseForegroundColor = primary ? Tone(0x271C1B) : Tone(0xF0F1EE);
        cfg.subtitleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attrs){
            NSMutableDictionary *s = [attrs mutableCopy]; s[NSForegroundColorAttributeName] = Tone(0xB9C2C6); return s;
        };
        cfg.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attrs){
            NSMutableDictionary *s = [attrs mutableCopy];
            s[NSFontAttributeName] = [UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]];
            return s;
        };
        button.configuration = cfg;
        button.contentHorizontalAlignment = primary ? UIControlContentHorizontalAlignmentCenter : UIControlContentHorizontalAlignmentLeading;
        Surface(button);
        if (primary) { button.backgroundColor = Tone(0xF4BCAE); button.layer.borderWidth = 0; }
        button.tag = action;
        button.accessibilityLabel = detail.length ? [NSString stringWithFormat:@"%@, %@", title, detail] : title;
        [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:primary ? 46 : 55].active = YES;
        [stack addArrangedSubview:button]; break;
    }
    case XyoDeveloper: {
        UIView *card = [UIView new]; Surface(card); UIStackView *inside = Column(12);
        inside.alignment = UIStackViewAlignmentLeading; [card addSubview:inside]; Inset(inside, card, 20);
        UIImageView *logo = [[UIImageView alloc] initWithImage:XyoImage(@"xyostudio.png")];
        logo.contentMode = UIViewContentModeScaleAspectFit; logo.layer.cornerRadius = 12; logo.clipsToBounds = YES;
        [logo.widthAnchor constraintEqualToConstant:64].active = YES; [logo.heightAnchor constraintEqualToConstant:64].active = YES;
        [inside addArrangedSubview:logo];
        [inside addArrangedSubview:Text(title, 24, UIFontWeightBold, UIColor.whiteColor)];
        [inside addArrangedSubview:Text(detail, 16, UIFontWeightRegular, Tone(0xBEC7CC))];
        [stack addArrangedSubview:card]; break;
    }
    case XyoNote:
        [stack addArrangedSubview:Text(title, 16, UIFontWeightRegular, Tone(0xC0C8CD))]; break;
    }
}
- (void)buttonPressed:(UIButton *)button { [self activate:(uint32_t)button.tag]; }
- (NSArray<UIKeyCommand *> *)keyCommands {
    return @[
        [UIKeyCommand keyCommandWithInput:UIKeyInputUpArrow modifierFlags:0 action:@selector(keyUp)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputDownArrow modifierFlags:0 action:@selector(keyDown)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputLeftArrow modifierFlags:0 action:@selector(previousTab)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputRightArrow modifierFlags:0 action:@selector(nextTab)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputEscape modifierFlags:0 action:@selector(keyEscape)],
        [UIKeyCommand keyCommandWithInput:@"\r" modifierFlags:0 action:@selector(keyReturn)]
    ];
}
- (void)keyUp {
    if ([_accountMenu handleKeyInput:UIKeyInputUpArrow]) return;
    [self previousTab];
}
- (void)keyDown {
    if ([_accountMenu handleKeyInput:UIKeyInputDownArrow]) return;
    [self nextTab];
}
- (void)keyEscape {
    [_accountMenu handleKeyInput:UIKeyInputEscape];
}
- (void)keyReturn {
    [_accountMenu handleKeyInput:@"\r"];
}
- (void)stepTab:(NSInteger)delta {
    NSArray<NSNumber *> *actions = _rail.tabActions;
    if (!actions.count) return;
    NSUInteger idx = [actions indexOfObject:@(_state.page)];
    if (idx == NSNotFound) idx = 0;
    NSInteger next = ((NSInteger)idx + delta + (NSInteger)actions.count) % (NSInteger)actions.count;
    [self activate:actions[next].unsignedIntValue];
}
- (void)previousTab { [self stepTab:-1]; }
- (void)nextTab { [self stepTab:1]; }
@end

#ifdef XYO_EMBEDDED
UIViewController *XyoCreateGameMenu(id<XyoBedrockRuntime> runtime) {
    XyoController *menu=[XyoController new];
    menu.gameSession=runtime;
    return menu;
}
#else
@interface XyoScene : UIResponder <UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,weak) XyoSplash *splash;
@end
@implementation XyoScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [XyoController new];
    UIView *root = self.window.rootViewController.view;
    XyoSplash *splash = [[XyoSplash alloc] initWithFrame:root.bounds];
    [root addSubview:splash]; self.splash = splash;
    [self.window makeKeyAndVisible];
#ifdef XYO_JAVA
    if ([NSProcessInfo.processInfo.arguments containsObject:@"-XyoCheckJava"]) XyoCheckJavaVM();
#endif
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    UIWindowSceneGeometryPreferencesIOS *geometry = [[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskLandscape];
    [windowScene requestGeometryUpdateWithPreferences:geometry errorHandler:nil];
}
- (void)sceneDidBecomeActive:(UIScene *)scene { [self.splash resume]; }
- (void)sceneWillResignActive:(UIScene *)scene { [self.splash pause]; }
@end
@interface XyoApp : UIResponder <UIApplicationDelegate> @end
@implementation XyoApp @end
int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(XyoApp.class)); }
}
#endif
