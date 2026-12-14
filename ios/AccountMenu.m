// Lucian UX/UI Prompt #408 · MIT License (c) 2026 Seokwoooo · https://lucianlabs.dev/uxui-prompt/#408
#import "Workspace.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *U408Hex(unsigned hex, CGFloat alpha) {
    return [UIColor colorWithRed:((hex >> 16) & 255) / 255.0
                           green:((hex >> 8) & 255) / 255.0
                            blue:(hex & 255) / 255.0
                           alpha:alpha];
}

@interface XyoAccountMenuRow : UIButton
@property(nonatomic, assign) BOOL isDanger;
@property(nonatomic, assign) BOOL keyboardFocused;
@property(nonatomic, strong) UIImageView *glyphView;
@property(nonatomic, strong) UILabel *titleView;
- (void)applyDark:(BOOL)dark;
@end

@implementation XyoAccountMenuRow
- (instancetype)initWithTitle:(NSString *)title icon:(NSString *)iconName danger:(BOOL)danger traits:(UITraitCollection *)traits {
    if ((self = [super initWithFrame:CGRectZero])) {
        _isDanger = danger;
        self.layer.cornerRadius = 10;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.accessibilityLabel = title;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        _glyphView = [[UIImageView alloc] initWithImage:XyoIcon(iconName, 18, traits)];
        _glyphView.contentMode = UIViewContentModeScaleAspectFit;
        _glyphView.translatesAutoresizingMaskIntoConstraints = NO;
        _glyphView.userInteractionEnabled = NO;

        _titleView = [UILabel new];
        _titleView.text = title;
        _titleView.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
        _titleView.translatesAutoresizingMaskIntoConstraints = NO;
        _titleView.userInteractionEnabled = NO;

        [self addSubview:_glyphView];
        [self addSubview:_titleView];
        [NSLayoutConstraint activateConstraints:@[
            [self.heightAnchor constraintEqualToConstant:36],
            [_glyphView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:10],
            [_glyphView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [_glyphView.widthAnchor constraintEqualToConstant:18],
            [_glyphView.heightAnchor constraintEqualToConstant:18],
            [_titleView.leadingAnchor constraintEqualToAnchor:_glyphView.trailingAnchor constant:10],
            [_titleView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
            [_titleView.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]
        ]];
        [self applyDark:traits.userInterfaceStyle != UIUserInterfaceStyleLight];
    }
    return self;
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [self applyDark:self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight];
}
- (void)setKeyboardFocused:(BOOL)keyboardFocused {
    _keyboardFocused = keyboardFocused;
    [self applyDark:self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight];
}
- (void)applyDark:(BOOL)dark {
    UIColor *ink = dark ? U408Hex(0xF4F0E8, 1) : U408Hex(0x16151B, 1);
    UIColor *ink2 = dark ? U408Hex(0xF4F0E8, 0.68) : U408Hex(0x57535F, 1);
    UIColor *danger = dark ? U408Hex(0xFF7D8C, 1) : U408Hex(0xD93A55, 1);
    UIColor *surface2 = dark ? U408Hex(0x1A1B25, 1) : U408Hex(0xF5F3EF, 1);
    BOOL active = self.highlighted || self.keyboardFocused;
    _titleView.textColor = _isDanger ? danger : ink;
    _glyphView.tintColor = _isDanger ? danger : ink2;
    if (active) {
        self.backgroundColor = _isDanger ? [danger colorWithAlphaComponent:0.12] : surface2;
    } else {
        self.backgroundColor = UIColor.clearColor;
    }
}
@end

@implementation XyoAccountMenu {
    UIView *_avatarRing;
    UIButton *_avatarButton;
    UIImageView *_avatarImage;
    UIView *_statusDot;
    UIView *_menuCard;
    UIView *_arrow;
    UIStackView *_menuStack;
    UIView *_headerBox;
    UILabel *_nameLabel;
    UILabel *_subLabel;
    UIView *_separator;
    NSArray<XyoAccountMenuRow *> *_rows;
    NSArray<UIView *> *_staggerItems;
    BOOL _isOpen;
    BOOL _loggedIn;
    NSInteger _focusedIndex;
    NSUInteger _animToken;
}

- (BOOL)isOpen { return _isOpen; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _focusedIndex = -1;

        _avatarRing = [UIView new];
        _avatarRing.userInteractionEnabled = NO;
        _avatarRing.layer.cornerRadius = 28;
        _avatarRing.layer.borderWidth = 2.5;
        _avatarRing.alpha = 0;
        [self addSubview:_avatarRing];

        _avatarButton = [UIButton buttonWithType:UIButtonTypeCustom];
        _avatarButton.layer.cornerRadius = 23;
        _avatarButton.clipsToBounds = YES;
        _avatarButton.backgroundColor = U408Hex(0xFFE1CC, 1);
        _avatarButton.accessibilityLabel = @"Mở menu tài khoản";
        _avatarButton.accessibilityIdentifier = @"u408-avatar";
        [_avatarButton addTarget:self action:@selector(avatarTouchDown) forControlEvents:UIControlEventTouchDown];
        [_avatarButton addTarget:self action:@selector(avatarTouchUp) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [_avatarButton addTarget:self action:@selector(avatarTapped) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:_avatarButton];

        _avatarImage = [[UIImageView alloc] initWithImage:XyoIcon(@"user-circle", 28, self.traitCollection)];
        _avatarImage.contentMode = UIViewContentModeScaleAspectFit;
        _avatarImage.userInteractionEnabled = NO;
        _avatarImage.frame = CGRectMake(9, 9, 28, 28);
        [_avatarButton addSubview:_avatarImage];

        _statusDot = [UIView new];
        _statusDot.userInteractionEnabled = NO;
        _statusDot.layer.cornerRadius = 6;
        _statusDot.layer.borderWidth = 2.5;
        [self addSubview:_statusDot];

        _menuCard = [UIView new];
        _menuCard.layer.cornerRadius = 16;
        _menuCard.layer.cornerCurve = kCACornerCurveContinuous;
        _menuCard.layer.borderWidth = 1;
        _menuCard.layer.shadowOffset = CGSizeMake(0, 18);
        _menuCard.layer.shadowRadius = 24;
        _menuCard.layer.shadowOpacity = 0.52;
        _menuCard.hidden = YES;
        _menuCard.alpha = 0;
        [self addSubview:_menuCard];

        _arrow = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, 10)];
        _arrow.layer.cornerRadius = 2;
        _arrow.transform = CGAffineTransformMakeRotation(M_PI_4);
        _arrow.userInteractionEnabled = NO;
        [_menuCard addSubview:_arrow];

        _menuStack = [UIStackView new];
        _menuStack.axis = UILayoutConstraintAxisVertical;
        _menuStack.spacing = 2;
        _menuStack.translatesAutoresizingMaskIntoConstraints = NO;
        [_menuCard addSubview:_menuStack];
        [NSLayoutConstraint activateConstraints:@[
            [_menuStack.leadingAnchor constraintEqualToAnchor:_menuCard.leadingAnchor constant:6],
            [_menuStack.trailingAnchor constraintEqualToAnchor:_menuCard.trailingAnchor constant:-6],
            [_menuStack.topAnchor constraintEqualToAnchor:_menuCard.topAnchor constant:6],
            [_menuStack.bottomAnchor constraintEqualToAnchor:_menuCard.bottomAnchor constant:-6]
        ]];

        _headerBox = [UIView new];
        UIStackView *hdStack = [UIStackView new];
        hdStack.axis = UILayoutConstraintAxisVertical;
        hdStack.spacing = 2;
        hdStack.translatesAutoresizingMaskIntoConstraints = NO;
        _nameLabel = [UILabel new];
        _nameLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        _nameLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        _subLabel = [UILabel new];
        _subLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
        _subLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [hdStack addArrangedSubview:_nameLabel];
        [hdStack addArrangedSubview:_subLabel];
        [_headerBox addSubview:hdStack];
        [NSLayoutConstraint activateConstraints:@[
            [hdStack.leadingAnchor constraintEqualToAnchor:_headerBox.leadingAnchor constant:10],
            [hdStack.trailingAnchor constraintEqualToAnchor:_headerBox.trailingAnchor constant:-10],
            [hdStack.topAnchor constraintEqualToAnchor:_headerBox.topAnchor constant:8],
            [hdStack.bottomAnchor constraintEqualToAnchor:_headerBox.bottomAnchor constant:-10]
        ]];

        XyoAccountMenuRow *rAccounts = [[XyoAccountMenuRow alloc] initWithTitle:@"Tài khoản" icon:@"user-circle" danger:NO traits:self.traitCollection];
        XyoAccountMenuRow *rSettings = [[XyoAccountMenuRow alloc] initWithTitle:@"Cài đặt" icon:@"sliders-horizontal" danger:NO traits:self.traitCollection];
        XyoAccountMenuRow *rHelp = [[XyoAccountMenuRow alloc] initWithTitle:@"Trợ giúp" icon:@"question" danger:NO traits:self.traitCollection];
        XyoAccountMenuRow *rLogout = [[XyoAccountMenuRow alloc] initWithTitle:@"Đăng xuất" icon:@"sign-out" danger:YES traits:self.traitCollection];

        rAccounts.tag = 0; rSettings.tag = 1; rHelp.tag = 2; rLogout.tag = 3;
        _rows = @[rAccounts, rSettings, rHelp, rLogout];
        for (XyoAccountMenuRow *row in _rows) {
            [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
        }

        _separator = [UIView new];
        UIView *sepLine = [UIView new];
        sepLine.tag = 99;
        sepLine.translatesAutoresizingMaskIntoConstraints = NO;
        [_separator addSubview:sepLine];
        [NSLayoutConstraint activateConstraints:@[
            [_separator.heightAnchor constraintEqualToConstant:11],
            [sepLine.leadingAnchor constraintEqualToAnchor:_separator.leadingAnchor constant:4],
            [sepLine.trailingAnchor constraintEqualToAnchor:_separator.trailingAnchor constant:-4],
            [sepLine.centerYAnchor constraintEqualToAnchor:_separator.centerYAnchor],
            [sepLine.heightAnchor constraintEqualToConstant:1]
        ]];

        _staggerItems = @[_headerBox, rAccounts, rSettings, rHelp, _separator, rLogout];
        for (UIView *v in _staggerItems) [_menuStack addArrangedSubview:v];

        [self updateAccountName:nil subtitle:nil provider:nil loggedIn:NO];
        [self applyTheme];
    }
    return self;
}

- (BOOL)shouldReduceMotion {
    return self.reduceMotion || UIAccessibilityIsReduceMotionEnabled();
}

- (void)applyTheme {
    BOOL dark = self.traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight;
    UIColor *page = dark ? U408Hex(0x121619, 1) : U408Hex(0xF4F2EE, 1);
    UIColor *surface = dark ? U408Hex(0x13141C, 1) : U408Hex(0xFFFFFF, 1);
    UIColor *ink = dark ? U408Hex(0xF4F0E8, 1) : U408Hex(0x16151B, 1);
    UIColor *ink3 = dark ? U408Hex(0xF4F0E8, 0.42) : U408Hex(0x8E8A97, 1);
    UIColor *line = dark ? U408Hex(0xFFFFFF, 0.08) : U408Hex(0x16151B, 0.09);
    UIColor *accent = dark ? U408Hex(0xB7A4FF, 1) : U408Hex(0x6A57F2, 1);
    UIColor *mint = dark ? U408Hex(0x7EE8C0, 1) : U408Hex(0x119C72, 1);

    _avatarRing.backgroundColor = page;
    _avatarRing.layer.borderColor = accent.CGColor;
    _statusDot.backgroundColor = _loggedIn ? mint : ink3;
    _statusDot.layer.borderColor = page.CGColor;
    _menuCard.backgroundColor = surface;
    _menuCard.layer.borderColor = line.CGColor;
    _menuCard.layer.shadowColor = (dark ? UIColor.blackColor : U408Hex(0x281E50, 1)).CGColor;
    _arrow.backgroundColor = surface;
    _arrow.layer.borderColor = line.CGColor;
    _arrow.layer.borderWidth = 0.8;
    _nameLabel.textColor = ink;
    _subLabel.textColor = ink3;
    UIView *sepLine = [_separator viewWithTag:99];
    sepLine.backgroundColor = line;
    for (XyoAccountMenuRow *row in _rows) [row applyDark:dark];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self applyTheme];
}

- (void)updateAccountName:(NSString *)name subtitle:(NSString *)subtitle provider:(NSString *)provider loggedIn:(BOOL)loggedIn {
    _loggedIn = loggedIn;
    _nameLabel.text = name.length ? name : @"Chưa đăng nhập";
    _subLabel.text = subtitle.length ? subtitle : @"Chọn Tài khoản để thêm";
    if (loggedIn && provider.length) {
        UIImage *art = XyoArtwork(provider, 30, self.traitCollection);
        if (art) {
            _avatarImage.image = art;
            _avatarImage.tintColor = nil;
            _avatarImage.frame = CGRectMake(8, 8, 30, 30);
            _avatarButton.backgroundColor = U408Hex(0x242836, 1);
        } else {
            _avatarImage.image = XyoIcon(@"user-circle", 28, self.traitCollection);
            _avatarImage.tintColor = U408Hex(0x2B2238, 1);
            _avatarImage.frame = CGRectMake(9, 9, 28, 28);
            _avatarButton.backgroundColor = U408Hex(0xFFE1CC, 1);
        }
    } else {
        _avatarImage.image = XyoIcon(@"user-circle", 28, self.traitCollection);
        _avatarImage.tintColor = U408Hex(0x2B2238, 1);
        _avatarImage.frame = CGRectMake(9, 9, 28, 28);
        _avatarButton.backgroundColor = U408Hex(0xFFE1CC, 1);
    }
    XyoAccountMenuRow *logoutRow = _rows.lastObject;
    logoutRow.enabled = loggedIn;
    logoutRow.alpha = loggedIn ? 1.0 : 0.45;
    [self applyTheme];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    UIEdgeInsets safe = self.safeAreaInsets;
    CGFloat rightEdge = self.bounds.size.width - safe.right - 14;
    CGFloat topY = safe.top + 10;
    CGFloat avSize = 46;
    CGRect avFrame = CGRectMake(rightEdge - avSize, topY, avSize, avSize);
    _avatarButton.bounds = CGRectMake(0, 0, avSize, avSize);
    _avatarButton.center = CGPointMake(CGRectGetMidX(avFrame), CGRectGetMidY(avFrame));
    _avatarRing.frame = CGRectInset(avFrame, -5, -5);
    _statusDot.frame = CGRectMake(CGRectGetMidX(avFrame) + 11, topY + 33, 12, 12);

    CGFloat menuW = 232;
    CGSize fit = [_menuCard systemLayoutSizeFittingSize:CGSizeMake(menuW, UILayoutFittingCompressedSize.height)
                          withHorizontalFittingPriority:UILayoutPriorityRequired
                                verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    CGFloat menuH = MAX(210, fit.height);
    CGFloat menuX = rightEdge - menuW;
    CGFloat menuY = topY + 58;

    // Anchor point positioned at avatar center relative to menuCard so spring unfolds from avatar.
    CGFloat anchorX = (CGRectGetMidX(avFrame) - menuX) / menuW;
    CGFloat anchorY = -35.0 / menuH;
    CGAffineTransform saved = _menuCard.transform;
    _menuCard.transform = CGAffineTransformIdentity;
    _menuCard.layer.anchorPoint = CGPointMake(anchorX, anchorY);
    _menuCard.bounds = CGRectMake(0, 0, menuW, menuH);
    _menuCard.center = CGPointMake(menuX + menuW * anchorX, menuY + menuH * anchorY);
    _menuCard.transform = saved;

    _arrow.center = CGPointMake(CGRectGetMidX(avFrame) - menuX, 0);
}

- (void)avatarTouchDown {
    if (self.shouldReduceMotion) return;
    [UIView animateWithDuration:0.10 animations:^{
        self->_avatarButton.transform = CGAffineTransformMakeScale(0.94, 0.94);
    }];
}

- (void)avatarTouchUp {
    if (self.shouldReduceMotion) {
        _avatarButton.transform = CGAffineTransformIdentity;
        return;
    }
    UICubicTimingParameters *spring = [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.34, 1.45) controlPoint2:CGPointMake(0.64, 1.0)];
    UIViewPropertyAnimator *anim = [[UIViewPropertyAnimator alloc] initWithDuration:0.45 timingParameters:spring];
    [anim addAnimations:^{ self->_avatarButton.transform = CGAffineTransformIdentity; }];
    [anim startAnimation];
}

- (void)avatarTapped {
    [self avatarTouchUp];
    if (_isOpen) [self closeMenuReturningFocus:NO];
    else [self openMenuFocusingIndex:-1];
}

- (void)setFocusIndex:(NSInteger)index {
    _focusedIndex = index;
    for (NSInteger i = 0; i < (NSInteger)_rows.count; i++) {
        _rows[i].keyboardFocused = (i == index);
    }
}

- (void)openMenuFocusingIndex:(NSInteger)index {
    if (_isOpen) {
        if (index >= 0) [self setFocusIndex:index % (NSInteger)_rows.count];
        return;
    }
    _isOpen = YES;
    _animToken++;
    [self setFocusIndex:index >= 0 ? (index % (NSInteger)_rows.count) : -1];
    [self layoutIfNeeded];
    _menuCard.hidden = NO;

    if (self.shouldReduceMotion) {
        _avatarRing.alpha = 1;
        _menuCard.alpha = 1;
        _menuCard.transform = CGAffineTransformIdentity;
        for (UIView *item in _staggerItems) {
            item.alpha = (item == _rows.lastObject && !_loggedIn) ? 0.45 : 1.0;
            item.transform = CGAffineTransformIdentity;
        }
        return;
    }

    _menuCard.transform = CGAffineTransformMakeScale(0.16, 0.16);
    _menuCard.alpha = 0;
    for (UIView *item in _staggerItems) {
        item.alpha = 0;
        item.transform = CGAffineTransformMakeTranslation(0, -6);
    }

    [UIView animateWithDuration:0.30 animations:^{ self->_avatarRing.alpha = 1; }];
    [UIView animateWithDuration:0.15 animations:^{ self->_menuCard.alpha = 1; }];

    UICubicTimingParameters *spring = [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.34, 1.45) controlPoint2:CGPointMake(0.64, 1.0)];
    UIViewPropertyAnimator *cardAnim = [[UIViewPropertyAnimator alloc] initWithDuration:0.55 timingParameters:spring];
    [cardAnim addAnimations:^{ self->_menuCard.transform = CGAffineTransformIdentity; }];
    [cardAnim startAnimation];

    for (NSUInteger i = 0; i < _staggerItems.count; i++) {
        UIView *item = _staggerItems[i];
        CGFloat delay = 0.070 + i * 0.035;
        CGFloat targetAlpha = (item == _rows.lastObject && !_loggedIn) ? 0.45 : 1.0;
        [UIView animateWithDuration:0.15 delay:delay options:UIViewAnimationOptionCurveEaseOut animations:^{
            item.alpha = targetAlpha;
        } completion:nil];
        UIViewPropertyAnimator *itemAnim = [[UIViewPropertyAnimator alloc] initWithDuration:0.35 timingParameters:spring];
        [itemAnim addAnimations:^{ item.transform = CGAffineTransformIdentity; }];
        [itemAnim startAnimationAfterDelay:delay];
    }
}

- (void)closeMenuReturningFocus:(BOOL)returnFocus {
    if (!_isOpen) return;
    _isOpen = NO;
    NSUInteger token = ++_animToken;
    [self setFocusIndex:-1];

    if (self.shouldReduceMotion) {
        _avatarRing.alpha = 0;
        _menuCard.alpha = 0;
        _menuCard.hidden = YES;
        _menuCard.transform = CGAffineTransformIdentity;
        if (returnFocus) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, _avatarButton);
        return;
    }

    [UIView animateWithDuration:0.20 animations:^{
        self->_avatarRing.alpha = 0;
        self->_menuCard.alpha = 0;
    }];
    UICubicTimingParameters *ease = [[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(0.2, 0.8) controlPoint2:CGPointMake(0.2, 1.0)];
    UIViewPropertyAnimator *closeAnim = [[UIViewPropertyAnimator alloc] initWithDuration:0.28 timingParameters:ease];
    [closeAnim addAnimations:^{
        self->_menuCard.transform = CGAffineTransformMakeScale(0.16, 0.16);
    }];
    __weak XyoAccountMenu *weakSelf = self;
    [closeAnim addCompletion:^(UIViewAnimatingPosition pos) {
        XyoAccountMenu *s = weakSelf;
        if (!s || s->_animToken != token || s->_isOpen) return;
        s->_menuCard.hidden = YES;
        s->_menuCard.transform = CGAffineTransformIdentity;
        if (returnFocus) UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, s->_avatarButton);
    }];
    [closeAnim startAnimation];
}

- (void)rowTapped:(XyoAccountMenuRow *)sender {
    NSInteger tag = sender.tag;
    [self closeMenuReturningFocus:YES];
    if (tag == 0 && self.onAccounts) self.onAccounts();
    else if (tag == 1 && self.onSettings) self.onSettings();
    else if (tag == 2 && self.onHelp) self.onHelp();
    else if (tag == 3 && _loggedIn && self.onLogout) self.onLogout();
}

- (BOOL)handleKeyInput:(NSString *)input {
    if (!_isOpen) return NO;
    NSInteger count = (NSInteger)_rows.count;
    if ([input isEqualToString:UIKeyInputEscape]) {
        [self closeMenuReturningFocus:YES];
        return YES;
    }
    if ([input isEqualToString:UIKeyInputDownArrow]) {
        [self setFocusIndex:(_focusedIndex + 1 + count) % count];
        return YES;
    }
    if ([input isEqualToString:UIKeyInputUpArrow]) {
        [self setFocusIndex:(_focusedIndex <= 0 ? count - 1 : _focusedIndex - 1)];
        return YES;
    }
    if (([input isEqualToString:@"\r"] || [input isEqualToString:@" "]) && _focusedIndex >= 0 && _focusedIndex < count) {
        [self rowTapped:_rows[_focusedIndex]];
        return YES;
    }
    return NO;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    CGPoint avPt = [self convertPoint:point toView:_avatarButton];
    if ([_avatarButton pointInside:avPt withEvent:event]) return _avatarButton;
    if (_isOpen) {
        CGPoint menuPt = [self convertPoint:point toView:_menuCard];
        if ([_menuCard pointInside:menuPt withEvent:event]) {
            return [_menuCard hitTest:menuPt withEvent:event] ?: _menuCard;
        }
        return self;
    }
    return nil;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_isOpen) [self closeMenuReturningFocus:NO];
}
@end
