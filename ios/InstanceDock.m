#import "Workspace.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *DockHex(unsigned hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 255) / 255.0
                           green:((hex >> 8) & 255) / 255.0
                            blue:(hex & 255) / 255.0
                           alpha:alpha];
}

@implementation XyoInstanceDock {
    UIView *_pill;
    UIScrollView *_scroll;
    UIStackView *_row;
    UIButton *_collapsedButton;
    UIImageView *_collapsedIcon;
    NSLayoutConstraint *_pillWidth;
    NSArray<NSDictionary *> *_instances;
    NSString *_activeID;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.clipsToBounds = NO;

        _pill = [UIView new];
        _pill.translatesAutoresizingMaskIntoConstraints = NO;
        _pill.layer.cornerRadius = 24;
        _pill.layer.cornerCurve = kCACornerCurveContinuous;
        _pill.layer.borderWidth = 1;
        _pill.layer.shadowOffset = CGSizeMake(0, 10);
        _pill.layer.shadowRadius = 18;
        _pill.layer.shadowOpacity = 0.42;
        _pill.clipsToBounds = NO;
        [self addSubview:_pill];

        _scroll = [UIScrollView new];
        _scroll.translatesAutoresizingMaskIntoConstraints = NO;
        _scroll.showsHorizontalScrollIndicator = NO;
        _scroll.showsVerticalScrollIndicator = NO;
        _scroll.alwaysBounceHorizontal = YES;
        _scroll.clipsToBounds = YES;
        _scroll.layer.cornerRadius = 22;
        [_pill addSubview:_scroll];

        _row = [UIStackView new];
        _row.axis = UILayoutConstraintAxisHorizontal;
        _row.alignment = UIStackViewAlignmentCenter;
        _row.spacing = 8;
        _row.translatesAutoresizingMaskIntoConstraints = NO;
        [_scroll addSubview:_row];

        _collapsedButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _collapsedButton.translatesAutoresizingMaskIntoConstraints = NO;
        _collapsedButton.layer.cornerRadius = 24;
        _collapsedButton.layer.cornerCurve = kCACornerCurveContinuous;
        _collapsedButton.accessibilityLabel = @"Mở danh sách instance";
        _collapsedButton.hidden = YES;
        _collapsedButton.alpha = 0;
        [_collapsedButton addTarget:self action:@selector(collapsedTapped) forControlEvents:UIControlEventTouchUpInside];
        [_pill addSubview:_collapsedButton];

        _collapsedIcon = [[UIImageView alloc] initWithImage:XyoArtwork(@"vanilla", 26, self.traitCollection)];
        _collapsedIcon.contentMode = UIViewContentModeScaleAspectFit;
        _collapsedIcon.translatesAutoresizingMaskIntoConstraints = NO;
        _collapsedIcon.userInteractionEnabled = NO;
        [_collapsedButton addSubview:_collapsedIcon];

        _pillWidth = [_pill.widthAnchor constraintEqualToConstant:54];
        [NSLayoutConstraint activateConstraints:@[
            [_pill.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
            [_pill.topAnchor constraintEqualToAnchor:self.topAnchor],
            [_pill.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
            [_pill.heightAnchor constraintEqualToConstant:54],
            _pillWidth,
            [_pill.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor],

            [_scroll.leadingAnchor constraintEqualToAnchor:_pill.leadingAnchor constant:6],
            [_scroll.trailingAnchor constraintEqualToAnchor:_pill.trailingAnchor constant:-6],
            [_scroll.topAnchor constraintEqualToAnchor:_pill.topAnchor constant:4],
            [_scroll.bottomAnchor constraintEqualToAnchor:_pill.bottomAnchor constant:-4],

            [_row.leadingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.leadingAnchor constant:2],
            [_row.trailingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.trailingAnchor constant:-2],
            [_row.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor],
            [_row.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor],
            [_row.heightAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.heightAnchor],

            [_collapsedButton.leadingAnchor constraintEqualToAnchor:_pill.leadingAnchor],
            [_collapsedButton.trailingAnchor constraintEqualToAnchor:_pill.trailingAnchor],
            [_collapsedButton.topAnchor constraintEqualToAnchor:_pill.topAnchor],
            [_collapsedButton.bottomAnchor constraintEqualToAnchor:_pill.bottomAnchor],
            [_collapsedIcon.centerXAnchor constraintEqualToAnchor:_collapsedButton.centerXAnchor],
            [_collapsedIcon.centerYAnchor constraintEqualToAnchor:_collapsedButton.centerYAnchor],
            [_collapsedIcon.widthAnchor constraintEqualToConstant:26],
            [_collapsedIcon.heightAnchor constraintEqualToConstant:26]
        ]];

        [self applyTheme];
    }
    return self;
}

- (void)applyTheme {
    BOOL dark = self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    _pill.backgroundColor = dark ? DockHex(0x13141C, 0.94) : DockHex(0xFFFFFF, 0.96);
    _pill.layer.borderColor = (dark ? DockHex(0xFFFFFF, 0.11) : DockHex(0x16151B, 0.10)).CGColor;
    _pill.layer.shadowColor = (dark ? UIColor.blackColor : DockHex(0x281E50, 1)).CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyTheme];
}

- (CGFloat)expandedWidth {
    NSUInteger itemCount = _instances.count + 1; // instances + "+" create button
    CGFloat contentW = itemCount * 42.0 + (itemCount > 1 ? (itemCount - 1) * 8.0 : 0.0) + 16.0;
    CGFloat maxW = self.bounds.size.width > 0 ? self.bounds.size.width : 420.0;
    return MIN(maxW, MAX(54.0, contentW));
}

- (void)reloadInstances:(NSArray<NSDictionary *> *)instances activeID:(NSString *)activeID {
    _instances = instances ?: @[];
    _activeID = activeID;
    for (UIView *v in _row.arrangedSubviews.copy) [v removeFromSuperview];

    BOOL dark = self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    UIColor *accent = dark ? DockHex(0xB7A4FF, 1) : DockHex(0x6A57F2, 1);
    UIColor *slotBg = dark ? DockHex(0x1F2230, 1) : DockHex(0xF1EFF7, 1);

    for (NSUInteger i = 0; i < _instances.count; i++) {
        NSDictionary *inst = _instances[i];
        BOOL active = _activeID.length && [inst[@"id"] isEqual:_activeID];
        UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
        btn.tag = (NSInteger)i;
        btn.backgroundColor = active ? [accent colorWithAlphaComponent:0.20] : slotBg;
        btn.layer.cornerRadius = 14;
        btn.layer.cornerCurve = kCACornerCurveContinuous;
        btn.layer.borderWidth = active ? 1.8 : 0.8;
        btn.layer.borderColor = (active ? accent : (dark ? DockHex(0xFFFFFF, 0.09) : DockHex(0x16151B, 0.08))).CGColor;
        btn.accessibilityLabel = [NSString stringWithFormat:@"Instance %@, Minecraft %@", inst[@"name"], inst[@"version"]];
        btn.accessibilityTraits = UIAccessibilityTraitButton | (active ? UIAccessibilityTraitSelected : 0);
        [btn addTarget:self action:@selector(instanceTapped:) forControlEvents:UIControlEventTouchUpInside];

        UIImageView *art = [[UIImageView alloc] initWithImage:XyoArtwork(@"vanilla", 26, self.traitCollection)];
        art.contentMode = UIViewContentModeScaleAspectFit;
        art.translatesAutoresizingMaskIntoConstraints = NO;
        art.userInteractionEnabled = NO;
        [btn addSubview:art];

        [NSLayoutConstraint activateConstraints:@[
            [btn.widthAnchor constraintEqualToConstant:42],
            [btn.heightAnchor constraintEqualToConstant:42],
            [art.centerXAnchor constraintEqualToAnchor:btn.centerXAnchor],
            [art.centerYAnchor constraintEqualToAnchor:btn.centerYAnchor],
            [art.widthAnchor constraintEqualToConstant:26],
            [art.heightAnchor constraintEqualToConstant:26]
        ]];
        [_row addArrangedSubview:btn];
    }

    UIButton *addBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    addBtn.backgroundColor = slotBg;
    addBtn.layer.cornerRadius = 14;
    addBtn.layer.cornerCurve = kCACornerCurveContinuous;
    addBtn.layer.borderWidth = 0.8;
    addBtn.layer.borderColor = (dark ? DockHex(0xFFFFFF, 0.12) : DockHex(0x16151B, 0.10)).CGColor;
    addBtn.accessibilityLabel = @"Tạo instance mới";
    [addBtn addTarget:self action:@selector(createTapped) forControlEvents:UIControlEventTouchUpInside];
    UIImageView *plus = [[UIImageView alloc] initWithImage:XyoIcon(@"plus-circle", 22, self.traitCollection)];
    plus.tintColor = accent;
    plus.contentMode = UIViewContentModeScaleAspectFit;
    plus.translatesAutoresizingMaskIntoConstraints = NO;
    plus.userInteractionEnabled = NO;
    [addBtn addSubview:plus];
    [NSLayoutConstraint activateConstraints:@[
        [addBtn.widthAnchor constraintEqualToConstant:42],
        [addBtn.heightAnchor constraintEqualToConstant:42],
        [plus.centerXAnchor constraintEqualToAnchor:addBtn.centerXAnchor],
        [plus.centerYAnchor constraintEqualToAnchor:addBtn.centerYAnchor],
        [plus.widthAnchor constraintEqualToConstant:22],
        [plus.heightAnchor constraintEqualToConstant:22]
    ]];
    [_row addArrangedSubview:addBtn];

    _pillWidth.constant = _collapsed ? 54.0 : self.expandedWidth;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat target = _collapsed ? 54.0 : self.expandedWidth;
    if (fabs(_pillWidth.constant - target) > 0.5) {
        _pillWidth.constant = target;
    }
}

- (void)setCollapsed:(BOOL)collapsed {
    [self setCollapsed:collapsed animated:NO];
}

- (void)setCollapsed:(BOOL)collapsed animated:(BOOL)animated {
    _collapsed = collapsed;
    CGFloat targetW = collapsed ? 54.0 : self.expandedWidth;
    BOOL animate = animated && !self.reduceMotion && !UIAccessibilityIsReduceMotionEnabled();

    if (!collapsed) _scroll.hidden = NO;
    else _collapsedButton.hidden = NO;

    void (^changes)(void) = ^{
        self->_pillWidth.constant = targetW;
        self->_scroll.alpha = collapsed ? 0.0 : 1.0;
        self->_collapsedButton.alpha = collapsed ? 1.0 : 0.0;
        [self layoutIfNeeded];
    };
    void (^done)(BOOL) = ^(BOOL finished) {
        self->_scroll.hidden = self->_collapsed;
        self->_collapsedButton.hidden = !self->_collapsed;
    };

    if (!animate) {
        changes();
        done(YES);
        return;
    }
    UICubicTimingParameters *spring = [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.24, 1.12) controlPoint2:CGPointMake(0.42, 1.0)];
    UIViewPropertyAnimator *anim = [[UIViewPropertyAnimator alloc] initWithDuration:0.38 timingParameters:spring];
    [anim addAnimations:changes];
    [anim addCompletion:^(UIViewAnimatingPosition pos) { done(YES); }];
    [anim startAnimation];
}

- (void)instanceTapped:(UIButton *)sender {
    NSInteger idx = sender.tag;
    if (idx >= 0 && idx < (NSInteger)_instances.count && self.onSelectInstance) {
        self.onSelectInstance(_instances[idx]);
    }
}

- (void)createTapped {
    if (self.onCreateInstance) self.onCreateInstance();
}

- (void)collapsedTapped {
    if (self.onExpandRequest) self.onExpandRequest();
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    CGPoint p = [self convertPoint:point toView:_pill];
    if ([_pill pointInside:p withEvent:event]) {
        return [_pill hitTest:p withEvent:event] ?: _pill;
    }
    return nil;
}
@end
