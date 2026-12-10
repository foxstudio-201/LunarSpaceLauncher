#import "XyoUI.h"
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

@interface XyoHeroView : UIView @end
@implementation XyoHeroView {
    CAGradientLayer *_shade;
}
- (instancetype)initWithTitle:(NSString *)title detail:(NSString *)detail {
    if ((self=[super initWithFrame:CGRectZero])) {
        self.clipsToBounds = YES;
        self.layer.cornerRadius = 22; self.layer.cornerCurve = kCACornerCurveContinuous;
        UIImageView *art = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"sakura-valley.jpg"]];
        art.contentMode = UIViewContentModeScaleAspectFill; art.clipsToBounds = YES;
        art.frame = self.bounds; art.autoresizingMask = UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        [self addSubview:art];
        _shade = [CAGradientLayer layer];
        _shade.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor,(id)[UIColor colorWithWhite:.025 alpha:.87].CGColor];
        _shade.locations = @[@.32,@1];
        [self.layer addSublayer:_shade];
        UILabel *name = Text(title,36,UIFontWeightHeavy,UIColor.whiteColor);
        UILabel *edition = Text(detail.uppercaseString,12,UIFontWeightBold,Tone(0xF8E9E3));
        UIStackView *caption = Column(2);
        [caption addArrangedSubview:name]; [caption addArrangedSubview:edition];
        caption.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:caption];
        [NSLayoutConstraint activateConstraints:@[
            [caption.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:17],
            [caption.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-14],
            [caption.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-17],
            [caption.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:20]
        ]];
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@",title,detail];
        self.accessibilityTraits = UIAccessibilityTraitImage;
    }
    return self;
}
- (void)layoutSubviews { [super layoutSubviews]; _shade.frame=self.bounds; }
@end

@interface XyoController : UIViewController
- (void)element:(XyoKind)kind action:(uint32_t)action title:(NSString *)title detail:(NSString *)detail icon:(NSString *)icon;
@end

static void Visit(void *context, uint32_t kind, uint32_t action, const char *title, const char *detail, const char *icon) {
    [(__bridge XyoController *)context element:(XyoKind)kind action:action title:@(title) detail:@(detail) icon:@(icon)];
}

@implementation XyoController {
    XyoState _state;
    XyoRail *_rail;
    UIScrollView *_scroll;
    UIStackView *_content, *_homeBody, *_homeControls;
    UILabel *_heading;
    NSLayoutConstraint *_railHeight, *_heroHeight, *_heroColumnWidth;
    UIView *_hero;
    BOOL _wide;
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
    _rail = [XyoRail new]; _rail.translatesAutoresizingMaskIntoConstraints = NO;
    __weak XyoController *weakSelf = self;
    _rail.onSelect = ^(NSInteger i){ [weakSelf activate:(uint32_t)i]; };
    [self.view addSubview:_rail];
    _scroll = [UIScrollView new]; _scroll.translatesAutoresizingMaskIntoConstraints = NO;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scroll.showsVerticalScrollIndicator = NO;
    [self.view addSubview:_scroll];
    _content = Column(13); _content.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_content];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide, *area = _scroll.contentLayoutGuide;
    _railHeight = [_rail.heightAnchor constraintEqualToConstant:350];
    [NSLayoutConstraint activateConstraints:@[
        [_rail.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:5],
        [_rail.widthAnchor constraintEqualToConstant:106],_railHeight,
        [_rail.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor],
        [_scroll.leadingAnchor constraintEqualToAnchor:_rail.trailingAnchor constant:7],
        [_scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-14],
        [_scroll.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [_content.leadingAnchor constraintEqualToAnchor:area.leadingAnchor],
        [_content.trailingAnchor constraintEqualToAnchor:area.trailingAnchor],
        [_content.topAnchor constraintEqualToAnchor:area.topAnchor constant:16],
        [_content.bottomAnchor constraintEqualToAnchor:area.bottomAnchor constant:-20],
        [_content.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor]
    ]];
    [self render:NO];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat h = self.view.safeAreaLayoutGuide.layoutFrame.size.height;
    _railHeight.constant = MIN(350, MAX(246,h-12));
    CGFloat w = _scroll.bounds.size.width;
    BOOL wide = w >= 520 && !UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory);
    if (_wide != wide) { _wide = wide; }
    if (_homeBody) {
        _homeBody.axis = wide ? UILayoutConstraintAxisHorizontal : UILayoutConstraintAxisVertical;
        _homeBody.alignment = wide ? UIStackViewAlignmentTop : UIStackViewAlignmentFill;
        _heroColumnWidth.active = wide;
        _heroHeight.constant = wide ? 210 : MIN(310, MAX(195,w*.88));
    }
}
- (void)activate:(uint32_t)action {
    XyoState old = _state;
    _state = xyo_activate(_state,action);
    if (!memcmp(&old,&_state,sizeof(old))) return;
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
    _heroColumnWidth.active = NO;
    for (UIView *v in _content.arrangedSubviews.copy) [v removeFromSuperview];
    _homeBody=nil; _homeControls=nil; _hero=nil; _heroHeight=nil; _heroColumnWidth=nil;
    xyo_render(_state,(__bridge void *)self,Visit);
    [_rail selectTab:_state.page animated:animate && !_state.reduced_motion];
    [self.view setNeedsLayout];
}
- (void)element:(XyoKind)kind action:(uint32_t)action title:(NSString *)title detail:(NSString *)detail icon:(NSString *)icon {
    UIStackView *stack = _homeControls ?: _content;
    switch (kind) {
    case XyoTab:
        [_rail addTab:action label:title symbol:icon]; break;
    case XyoHeading: {
        UIStackView *header = [UIStackView new];
        header.alignment=UIStackViewAlignmentCenter; header.spacing=10;
        UIImageView *logo = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"xyostudio.png"]];
        logo.contentMode=UIViewContentModeScaleAspectFit;
        logo.layer.cornerRadius=9; logo.clipsToBounds=YES;
        [logo.widthAnchor constraintEqualToConstant:34].active=YES;
        [logo.heightAnchor constraintEqualToConstant:34].active=YES;
        [header addArrangedSubview:logo];
        _heading=Text(title,26,UIFontWeightBold,Tone(0xF4F4EF));
        _heading.accessibilityTraits=UIAccessibilityTraitHeader;
        [header addArrangedSubview:_heading];
        [_content addArrangedSubview:header]; [_content setCustomSpacing:18 afterView:header];
        break;
    }
    case XyoHero: {
        _homeBody = Column(14);
        [_content addArrangedSubview:_homeBody];
        _hero = [[XyoHeroView alloc] initWithTitle:title detail:detail];
        [_homeBody addArrangedSubview:_hero];
        _heroHeight=[_hero.heightAnchor constraintEqualToConstant:235];
        _heroHeight.priority=UILayoutPriorityDefaultHigh; _heroHeight.active=YES;
        _heroColumnWidth=[_hero.widthAnchor constraintEqualToAnchor:_homeBody.widthAnchor multiplier:.49];
        _homeControls=Column(10); [_homeBody addArrangedSubview:_homeControls];
        break;
    }
    case XyoSection: {
        UILabel *section=Text(title,18,UIFontWeightSemibold,Tone(0xF2F2ED));
        section.accessibilityTraits=UIAccessibilityTraitHeader; [stack addArrangedSubview:section];
        break;
    }
    case XyoRow:
    case XyoPrimary: {
        BOOL primary=kind==XyoPrimary;
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
        UIButtonConfiguration *cfg=UIButtonConfiguration.plainButtonConfiguration;
        cfg.title=title; cfg.subtitle=detail.length ? detail : nil;
        cfg.titleAlignment=UIButtonConfigurationTitleAlignmentLeading;
        cfg.titleLineBreakMode=NSLineBreakByWordWrapping;
        cfg.subtitleLineBreakMode=NSLineBreakByWordWrapping;
        cfg.titlePadding=3;
        cfg.image=XyoIcon(icon,24,self.traitCollection);
        cfg.imagePadding=11;
        cfg.contentInsets=NSDirectionalEdgeInsetsMake(11,14,11,14);
        cfg.baseForegroundColor=primary ? Tone(0x271C1B) : Tone(0xF0F1EE);
        cfg.subtitleTextAttributesTransformer=^NSDictionary *(NSDictionary *attrs){
            NSMutableDictionary *s=[attrs mutableCopy]; s[NSForegroundColorAttributeName]=Tone(0xB9C2C6); return s;
        };
        cfg.titleTextAttributesTransformer=^NSDictionary *(NSDictionary *attrs){
            NSMutableDictionary *s=[attrs mutableCopy];
            s[NSFontAttributeName]=[UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]];
            return s;
        };
        button.configuration=cfg;
        button.contentHorizontalAlignment=primary ? UIControlContentHorizontalAlignmentCenter : UIControlContentHorizontalAlignmentLeading;
        Surface(button);
        if(primary) { button.backgroundColor=Tone(0xF4BCAE); button.layer.borderWidth=0; }
        button.tag=action;
        button.accessibilityLabel=detail.length ? [NSString stringWithFormat:@"%@, %@",title,detail] : title;
        if (action == 100+_state.release) {
            button.accessibilityTraits |= UIAccessibilityTraitSelected;
            button.layer.borderColor=Tone(0xE8B1A6).CGColor;
            cfg.image=XyoIcon(@"check-circle",24,self.traitCollection); button.configuration=cfg;
        }
        [button addTarget:self action:@selector(buttonPressed:) forControlEvents:UIControlEventTouchUpInside];
        [button.heightAnchor constraintGreaterThanOrEqualToConstant:primary?46:55].active=YES;
        [stack addArrangedSubview:button]; break;
    }
    case XyoDeveloper: {
        UIView *card=[UIView new]; Surface(card); UIStackView *inside=Column(12);
        inside.alignment=UIStackViewAlignmentLeading; [card addSubview:inside]; Inset(inside,card,20);
        UIImageView *logo=[[UIImageView alloc] initWithImage:[UIImage imageNamed:@"xyostudio.png"]];
        logo.contentMode=UIViewContentModeScaleAspectFit; logo.layer.cornerRadius=12; logo.clipsToBounds=YES;
        [logo.widthAnchor constraintEqualToConstant:64].active=YES; [logo.heightAnchor constraintEqualToConstant:64].active=YES;
        [inside addArrangedSubview:logo];
        [inside addArrangedSubview:Text(title,24,UIFontWeightBold,UIColor.whiteColor)];
        [inside addArrangedSubview:Text(detail,16,UIFontWeightRegular,Tone(0xBEC7CC))];
        [stack addArrangedSubview:card]; break;
    }
    case XyoNote:
        [stack addArrangedSubview:Text(title,16,UIFontWeightRegular,Tone(0xC0C8CD))]; break;
    }
}
- (void)buttonPressed:(UIButton *)button { [self activate:(uint32_t)button.tag]; }
- (NSArray<UIKeyCommand *> *)keyCommands {
    return @[
        [UIKeyCommand keyCommandWithInput:UIKeyInputUpArrow modifierFlags:0 action:@selector(previousTab)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputDownArrow modifierFlags:0 action:@selector(nextTab)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputLeftArrow modifierFlags:0 action:@selector(previousTab)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputRightArrow modifierFlags:0 action:@selector(nextTab)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputUpArrow modifierFlags:UIKeyModifierAlternate action:@selector(previousTab)],
        [UIKeyCommand keyCommandWithInput:UIKeyInputDownArrow modifierFlags:UIKeyModifierAlternate action:@selector(nextTab)]
    ];
}
- (void)previousTab { [self activate:(_state.page+4)%5]; }
- (void)nextTab { [self activate:(_state.page+1)%5]; }
@end

@interface XyoScene : UIResponder <UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,weak) XyoSplash *splash;
@end
@implementation XyoScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    self.window=[[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController=[XyoController new];
    UIView *root=self.window.rootViewController.view;
    XyoSplash *splash=[[XyoSplash alloc] initWithFrame:root.bounds];
    [root addSubview:splash]; self.splash=splash;
    [self.window makeKeyAndVisible];
    UIWindowScene *windowScene=(UIWindowScene *)scene;
    UIWindowSceneGeometryPreferencesIOS *geometry=[[UIWindowSceneGeometryPreferencesIOS alloc] initWithInterfaceOrientations:UIInterfaceOrientationMaskLandscape];
    [windowScene requestGeometryUpdateWithPreferences:geometry errorHandler:nil];
}
- (void)sceneDidBecomeActive:(UIScene *)scene { [self.splash resume]; }
- (void)sceneWillResignActive:(UIScene *)scene { [self.splash pause]; }
@end
@interface XyoApp : UIResponder <UIApplicationDelegate> @end
@implementation XyoApp @end
int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc,argv,nil,NSStringFromClass(XyoApp.class)); }
}
