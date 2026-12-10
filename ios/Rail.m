// Lucian UX/UI Prompt #041 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#041
#import "XyoUI.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *Color(unsigned hex) {
    return [UIColor colorWithRed:((hex>>16)&255)/255. green:((hex>>8)&255)/255. blue:(hex&255)/255. alpha:1];
}

@implementation XyoRail {
    NSMutableArray<UIButton *> *_buttons;
    NSMutableArray<UIImageView *> *_icons;
    UIView *_bar;
    CAShapeLayer *_cutout;
    CAGradientLayer *_bubble;
    CADisplayLink *_clock;
    UIViewPropertyAnimator *_iconAnimator;
    NSInteger _selected;
    CGFloat _position, _velocity;
    BOOL _initialized;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self=[super initWithFrame:frame])) {
        _buttons=[NSMutableArray array]; _icons=[NSMutableArray array];
        _bar=[UIView new]; _bar.userInteractionEnabled=NO;
        _bar.layer.cornerCurve=kCACornerCurveContinuous;
        _cutout=[CAShapeLayer layer]; _cutout.fillRule=kCAFillRuleEvenOdd; _bar.layer.mask=_cutout;
        [self addSubview:_bar];
        _bubble=[CAGradientLayer layer]; _bubble.startPoint=CGPointMake(0,0); _bubble.endPoint=CGPointMake(1,.8);
        _bubble.locations=@[@0,@.55,@1];
        _bubble.shadowColor=Color(0x5B48FF).CGColor; _bubble.shadowOffset=CGSizeMake(-3,5);
        _bubble.shadowOpacity=.42; _bubble.shadowRadius=8;
        [self.layer addSublayer:_bubble];
        self.accessibilityContainerType=UIAccessibilityContainerTypeSemanticGroup;
        self.accessibilityLabel=@"Điều hướng launcher";
        [self colors];
    }
    return self;
}
- (void)colors {
    BOOL dark=self.traitCollection.userInterfaceStyle!=UIUserInterfaceStyleLight;
    _bar.backgroundColor=Color(dark?0x13141C:0xFFFFFF);
    _bar.layer.borderColor=[(dark?UIColor.whiteColor:Color(0x16151B)) colorWithAlphaComponent:.09].CGColor;
    _bar.layer.borderWidth=.65;
    _bubble.colors=dark?@[(id)Color(0xB7A4FF).CGColor,(id)Color(0x7DB4FF).CGColor,(id)Color(0xA5F2D3).CGColor]:
                        @[(id)Color(0x7B61FF).CGColor,(id)Color(0x3D8BFF).CGColor,(id)Color(0x1FB89A).CGColor];
    for (UIButton *b in _buttons) {
        BOOL active=b.tag==_selected;
        _icons[b.tag].tintColor=active?Color(dark?0x11142D:0xFFFFFF):Color(dark?0xB9B9D6:0x655F7D);
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev]; [self colors]; [self setNeedsLayout];
}
- (void)addTab:(NSInteger)index label:(NSString *)label symbol:(NSString *)symbol {
    if (index<_buttons.count) return;
    UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
    button.tag=index; button.accessibilityLabel=label;
    button.accessibilityIdentifier=[NSString stringWithFormat:@"nav-%ld",(long)index];
    [button addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:button]; [_buttons addObject:button];
    UIImageView *icon=[[UIImageView alloc] initWithImage:XyoIcon(symbol,30,self.traitCollection)];
    icon.contentMode=UIViewContentModeScaleAspectFit; icon.isAccessibilityElement=NO;
    [button addSubview:icon]; [_icons addObject:icon];
}
- (void)tap:(UIButton *)sender { if (self.onSelect) self.onSelect(sender.tag); }
- (void)selectTab:(NSInteger)index animated:(BOOL)animated {
    BOOL moving=animated && _initialized && _selected!=index && !UIAccessibilityIsReduceMotionEnabled();
    _selected=index;
    for (UIButton *b in _buttons) {
        BOOL selected=b.tag==index;
        b.accessibilityTraits=UIAccessibilityTraitButton | (selected?UIAccessibilityTraitSelected:0);
    }
    [self colors];
    if (!moving) {
        [_clock invalidate]; _clock=nil; _position=index; _velocity=0;
        [_iconAnimator stopAnimation:YES]; _iconAnimator=nil;
        [UIView performWithoutAnimation:^{ [self placeIcons]; }];
    } else {
        UICubicTimingParameters *spring=[[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(.34,1.45) controlPoint2:CGPointMake(.64,1)];
        // Capture the in-flight presentation positions before retargeting a rapid tap.
        if (_iconAnimator.running) {
            [_iconAnimator stopAnimation:NO];
            [_iconAnimator finishAnimationAtPosition:UIViewAnimatingPositionCurrent];
        }
        _iconAnimator=[[UIViewPropertyAnimator alloc] initWithDuration:.55 timingParameters:spring];
        _iconAnimator.userInteractionEnabled=YES;
        __weak XyoRail *weakSelf=self;
        [_iconAnimator addAnimations:^{ [weakSelf placeIcons]; }];
        [_iconAnimator startAnimation];
        if (!_clock) {
            _clock=[CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
            _clock.preferredFramesPerSecond=60;
            [_clock addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        }
    }
    _initialized=YES; [self setNeedsLayout];
}
- (void)step:(CADisplayLink *)sender {
    // Position is in tab slots; the original spring constants assume 60 steps/s.
    _velocity+=(_selected-_position)*.16-_velocity*.42;
    _position+=_velocity;
    if (UIAccessibilityIsReduceMotionEnabled() || (fabs(_selected-_position)<.004 && fabs(_velocity)<.004)) {
        _position=_selected; _velocity=0; [sender invalidate]; _clock=nil;
    }
    [self layoutBubble];
}
- (CGFloat)scale {
    return MIN(1,MIN(self.bounds.size.width/120., self.bounds.size.height/350.));
}
- (CGFloat)slot {
    return _buttons.count ? (self.bounds.size.height-28*self.scale)/_buttons.count : 0;
}
- (void)layoutBubble {
    CGFloat s=self.scale;
    if (s<=0) return;
    CGFloat edge=84*s, x=edge+4*s, y=14*s+(_position+.5)*self.slot, gap=42*s, r=31*s;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _bar.frame=CGRectMake(0,0,edge,self.bounds.size.height);
    _bar.layer.cornerRadius=28*s;
    UIBezierPath *p=[UIBezierPath bezierPathWithRect:_bar.bounds];
    [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x-gap,y-gap,2*gap,2*gap)]];
    _cutout.frame=_bar.bounds; _cutout.path=p.CGPath;
    _bubble.frame=CGRectMake(x-r,y-r,2*r,2*r); _bubble.cornerRadius=r;
    _bubble.shadowPath=[UIBezierPath bezierPathWithOvalInRect:_bubble.bounds].CGPath;
    [CATransaction commit];
}
- (void)placeIcons {
    CGFloat s=self.scale;
    for (UIButton *b in _buttons) {
        BOOL active=b.tag==_selected;
        CGFloat dy=b.bounds.size.height/2;
        UIImageView *icon=_icons[b.tag]; icon.bounds=CGRectMake(0,0,30*s,30*s);
        icon.center=CGPointMake((active?88:42)*s,dy);
    }
}
- (void)layoutSubviews {
    [super layoutSubviews]; [self layoutBubble];
    for (UIButton *b in _buttons) {
        b.frame=CGRectMake(0,14*self.scale+b.tag*self.slot,self.bounds.size.width,self.slot);
    }
    [self placeIcons];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) { [_clock invalidate]; _clock=nil; _position=_selected; _velocity=0; }
}
@end
