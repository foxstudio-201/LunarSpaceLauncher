// Lucian UX/UI Prompt #041 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#041
#import "XyoUI.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *Color(unsigned hex) {
    return [UIColor colorWithRed:((hex>>16)&255)/255. green:((hex>>8)&255)/255. blue:(hex&255)/255. alpha:1];
}

@implementation XyoRail {
    NSMutableArray<UIButton *> *_buttons;
    NSMutableArray<UIImageView *> *_icons;
    NSMutableArray<NSDictionary *> *_currentSpecs;
    NSMutableArray<NSDictionary *> *_pendingSpecs;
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
        _buttons=[NSMutableArray array];
        _icons=[NSMutableArray array];
        _currentSpecs=[NSMutableArray array];
        _pendingSpecs=[NSMutableArray array];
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
    for (NSUInteger i=0; i<_buttons.count; i++) {
        BOOL active=((NSInteger)i==_selected);
        _icons[i].tintColor=active?Color(dark?0x11142D:0xFFFFFF):Color(dark?0xB9B9D6:0x655F7D);
    }
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev]; [self colors]; [self setNeedsLayout];
}
- (void)beginTabs {
    [_pendingSpecs removeAllObjects];
}
- (void)addTab:(NSInteger)action label:(NSString *)label symbol:(NSString *)symbol {
    [_pendingSpecs addObject:@{@"action":@(action), @"label":label?:@"", @"symbol":symbol?:@""}];
}
- (NSArray<NSNumber *> *)tabActions {
    NSMutableArray<NSNumber *> *actions=[NSMutableArray arrayWithCapacity:_currentSpecs.count];
    for (NSDictionary *spec in _currentSpecs) [actions addObject:spec[@"action"]];
    return actions;
}
- (void)rebuildButtons {
    for (UIButton *b in _buttons) [b removeFromSuperview];
    [_buttons removeAllObjects];
    [_icons removeAllObjects];
    for (NSUInteger i=0; i<_currentSpecs.count; i++) {
        NSDictionary *spec=_currentSpecs[i];
        NSInteger action=[spec[@"action"] integerValue];
        UIButton *button=[UIButton buttonWithType:UIButtonTypeCustom];
        button.tag=action;
        button.accessibilityLabel=spec[@"label"];
        button.accessibilityIdentifier=[NSString stringWithFormat:@"nav-%ld",(long)action];
        [button addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:button]; [_buttons addObject:button];
        UIImageView *icon=[[UIImageView alloc] initWithImage:XyoIcon(spec[@"symbol"],30,self.traitCollection)];
        icon.contentMode=UIViewContentModeScaleAspectFit; icon.isAccessibilityElement=NO;
        [button addSubview:icon]; [_icons addObject:icon];
    }
}
- (void)commitTabsSelecting:(NSInteger)action animated:(BOOL)animated {
    BOOL structureChanged=![_currentSpecs isEqualToArray:_pendingSpecs];
    if (structureChanged) {
        _currentSpecs=[_pendingSpecs mutableCopy];
        [self rebuildButtons];
    }
    NSInteger index=NSNotFound;
    for (NSUInteger i=0; i<_currentSpecs.count; i++) {
        if ([_currentSpecs[i][@"action"] integerValue]==action) { index=(NSInteger)i; break; }
    }
    BOOL moving=animated && _initialized && !structureChanged && _selected!=index && _selected!=NSNotFound && index!=NSNotFound && !UIAccessibilityIsReduceMotionEnabled();
    _selected=index;
    for (NSUInteger i=0; i<_buttons.count; i++) {
        BOOL selected=(index!=NSNotFound && (NSInteger)i==index);
        _buttons[i].accessibilityTraits=UIAccessibilityTraitButton | (selected?UIAccessibilityTraitSelected:0);
    }
    [self colors];
    if (!moving) {
        [_clock invalidate]; _clock=nil; _position=(index==NSNotFound?0:index); _velocity=0;
        [_iconAnimator stopAnimation:YES]; _iconAnimator=nil;
        [self layoutIfNeeded];
        [UIView performWithoutAnimation:^{
            [self layoutBubble];
            [self placeIcons];
        }];
        if (structureChanged && animated && !UIAccessibilityIsReduceMotionEnabled()) {
            self.alpha=0.82;
            [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
                self.alpha=1.0;
            } completion:nil];
        }
    } else {
        UICubicTimingParameters *spring=[[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(.34,1.45) controlPoint2:CGPointMake(.64,1)];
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
- (void)tap:(UIButton *)sender { if (self.onSelect) self.onSelect(sender.tag); }
- (void)step:(CADisplayLink *)sender {
    _velocity+=(_selected-_position)*.16-_velocity*.42;
    _position+=_velocity;
    if (UIAccessibilityIsReduceMotionEnabled() || (fabs(_selected-_position)<.004 && fabs(_velocity)<.004)) {
        _position=_selected; _velocity=0; [sender invalidate]; _clock=nil;
    }
    [self layoutBubble];
}
- (CGFloat)scale {
    CGFloat minH=MAX(140., _buttons.count*62.);
    return MIN(1,MIN(self.bounds.size.width/120., self.bounds.size.height/minH));
}
- (CGFloat)slot {
    return _buttons.count ? (self.bounds.size.height-28*self.scale)/_buttons.count : 0;
}
- (CGFloat)bubbleRadius {
    CGFloat s=self.scale, slot=self.slot;
    return MIN(31*s, MAX(18*s, slot*0.44));
}
- (void)layoutBubble {
    CGFloat s=self.scale;
    if (s<=0 || !_buttons.count) return;
    CGFloat edge=84*s;
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    _bar.frame=CGRectMake(0,0,edge,self.bounds.size.height);
    _bar.layer.cornerRadius=28*s;
    UIBezierPath *p=[UIBezierPath bezierPathWithRect:_bar.bounds];
    if (_selected==NSNotFound) {
        _bubble.hidden=YES;
    } else {
        _bubble.hidden=NO;
        CGFloat x=edge+4*s, y=14*s+(_position+.5)*self.slot;
        CGFloat r=self.bubbleRadius, gap=r+11*s;
        [p appendPath:[UIBezierPath bezierPathWithOvalInRect:CGRectMake(x-gap,y-gap,2*gap,2*gap)]];
        _bubble.frame=CGRectMake(x-r,y-r,2*r,2*r); _bubble.cornerRadius=r;
        _bubble.shadowPath=[UIBezierPath bezierPathWithOvalInRect:_bubble.bounds].CGPath;
    }
    _cutout.frame=_bar.bounds; _cutout.path=p.CGPath;
    [CATransaction commit];
}
- (void)placeIcons {
    CGFloat s=self.scale;
    if (s<=0) return;
    CGFloat r=self.bubbleRadius;
    CGFloat iconSide=MIN(30*s, r*1.12);
    for (NSUInteger i=0; i<_buttons.count; i++) {
        UIButton *b=_buttons[i];
        BOOL active=((NSInteger)i==_selected);
        CGFloat dy=b.bounds.size.height/2;
        UIImageView *icon=_icons[i];
        icon.bounds=CGRectMake(0,0,iconSide,iconSide);
        icon.center=CGPointMake((active?88:42)*s,dy);
    }
}
- (void)layoutSubviews {
    [super layoutSubviews]; [self layoutBubble];
    for (NSUInteger i=0; i<_buttons.count; i++) {
        _buttons[i].frame=CGRectMake(0,14*self.scale+i*self.slot,self.bounds.size.width,self.slot);
    }
    [self placeIcons];
}
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) { [_clock invalidate]; _clock=nil; _position=_selected; _velocity=0; }
}
@end
