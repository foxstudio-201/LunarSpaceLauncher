#import "XyoUI.h"
#import <QuartzCore/QuartzCore.h>

static const NSInteger FrameCount = 156;
static const NSInteger FPS = 30;
static const NSInteger Lookahead = 4;

static UIImage *ReadFrame(NSInteger number) {
    NSString *name = [NSString stringWithFormat:@"frame_%03ld",(long)number];
    NSString *path = [NSBundle.mainBundle pathForResource:name ofType:@"jpg" inDirectory:@"splash"];
    return path ? [[UIImage imageWithContentsOfFile:path] imageByPreparingForDisplay] : nil;
}

@implementation XyoSplash {
    UIImageView *_picture;
    CADisplayLink *_clock;
    dispatch_queue_t _decoder;
    NSMutableDictionary<NSNumber *,UIImage *> *_ready;
    NSMutableSet<NSNumber *> *_pending;
    NSInteger _current, _shown;
    CFTimeInterval _started, _elapsed;
    BOOL _finished;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:.045 alpha:1];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.accessibilityViewIsModal = YES;
        self.isAccessibilityElement = YES;
        self.accessibilityLabel = @"Đang mở Xyo Launcher";
        _picture = [[UIImageView alloc] initWithFrame:self.bounds];
        _picture.autoresizingMask = self.autoresizingMask;
        _picture.contentMode = UIViewContentModeScaleAspectFill;
        _picture.clipsToBounds = YES;
        [self addSubview:_picture];
        _ready = [NSMutableDictionary dictionary];
        _pending = [NSMutableSet set];
        _decoder = dispatch_queue_create("studio.xyo.launcher.frames",DISPATCH_QUEUE_SERIAL);
        _current = 1;
        [self prefetch];
    }
    return self;
}
- (void)prefetch {
    for (NSInteger n=_current; n<=MIN(FrameCount,_current+Lookahead); n++) {
        NSNumber *key = @(n);
        if (n==_shown || _ready[key] || [_pending containsObject:key]) continue;
        if (_pending.count >= Lookahead+1) break;
        [_pending addObject:key];
        __weak XyoSplash *weakSelf = self;
        dispatch_async(_decoder,^{
            @autoreleasepool {
                if (!weakSelf) return;
                UIImage *img = ReadFrame(n);
                dispatch_async(dispatch_get_main_queue(),^{
                    XyoSplash *s = weakSelf;
                    if (!s || s->_finished) return;
                    [s->_pending removeObject:key];
                    if (!img) { [s finish:NO]; return; }
                    if (n > s->_shown) s->_ready[key]=img;
                });
            }
        });
    }
}
- (void)resume {
    if (_finished || _clock) return;
    if (UIAccessibilityIsReduceMotionEnabled() || [NSUserDefaults.standardUserDefaults boolForKey:@"reduceMotion"]) {
        [self finish:NO];
        return;
    }
    _started = CACurrentMediaTime();
    _clock = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    _clock.preferredFramesPerSecond = FPS;
    [_clock addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
- (void)pause {
    if (!_clock) return;
    _elapsed += CACurrentMediaTime()-_started;
    [_clock invalidate]; _clock=nil;
}
- (void)tick:(CADisplayLink *)sender {
    if (UIAccessibilityIsReduceMotionEnabled()) { [self finish:NO]; return; }
    CFTimeInterval elapsed = _elapsed + CACurrentMediaTime() - _started;
    if (elapsed >= (double)FrameCount/FPS) { [self finish:YES]; return; }
    _current = MIN(FrameCount, 1+(NSInteger)(elapsed*FPS));
    // Present the newest decoded frame up to the playhead, including a late
    // frame when the device could not keep up. Never retain the full sequence.
    for (NSNumber *key in [_ready.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        NSInteger n=key.integerValue;
        if (n>_current) break;
        if (n>_shown) { _picture.image=_ready[key]; _shown=n; }
        [_ready removeObjectForKey:key];
    }
    [self prefetch];
}
- (void)finish:(BOOL)animated {
    if (_finished) return;
    _finished=YES; [self pause]; [_ready removeAllObjects]; [_pending removeAllObjects];
    _picture.image=nil;
    if (!animated || !self.window || UIAccessibilityIsReduceMotionEnabled()) { [self removeFromSuperview]; return; }
    UIColor *ink=self.backgroundColor;
    self.backgroundColor=UIColor.clearColor;
    CGFloat half=ceil(CGRectGetHeight(self.bounds)/2);
    UIView *top=[[UIView alloc] initWithFrame:CGRectMake(0,0,CGRectGetWidth(self.bounds),half+1)];
    UIView *bottom=[[UIView alloc] initWithFrame:CGRectMake(0,half,CGRectGetWidth(self.bounds),half+1)];
    for (UIView *pane in @[top,bottom]) { pane.backgroundColor=ink; [self addSubview:pane]; }
    UICubicTimingParameters *curve=[[UICubicTimingParameters alloc] initWithControlPoint1:CGPointMake(.76,0) controlPoint2:CGPointMake(.24,1)];
    UIViewPropertyAnimator *split=[[UIViewPropertyAnimator alloc] initWithDuration:.92 timingParameters:curve];
    [split addAnimations:^{
        top.transform=CGAffineTransformMakeTranslation(0,-half-2);
        bottom.transform=CGAffineTransformMakeTranslation(0,half+2);
    }];
    [split addCompletion:^(UIViewAnimatingPosition end){ [self removeFromSuperview]; }];
    [split startAnimationAfterDelay:.15];
}
- (void)didMoveToWindow { [super didMoveToWindow]; if (!self.window) [self pause]; }
@end
