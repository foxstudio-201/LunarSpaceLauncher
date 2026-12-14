#import "GameOverlay.h"
#include <mach/mach.h>
#include <sys/resource.h>
#include <math.h>

static UIColor *Accent(void){return [UIColor colorWithRed:.55 green:.91 blue:.83 alpha:1];}
static NSUserDefaults *InputPrefs(void){return NSUserDefaults.standardUserDefaults;}
static double CPUSeconds(void){
    struct rusage usage={0};
    if(getrusage(RUSAGE_SELF,&usage)!=0)return NAN;
    return usage.ru_utime.tv_sec+usage.ru_stime.tv_sec+(usage.ru_utime.tv_usec+usage.ru_stime.tv_usec)*1e-6;
}
static unsigned long long Footprint(void){
    task_vm_info_data_t info={0};
    mach_msg_type_number_t count=TASK_VM_INFO_COUNT;
    if(task_info(mach_task_self(),TASK_VM_INFO,(task_info_t)&info,&count)!=KERN_SUCCESS)return 0;
    return info.phys_footprint;
}
static UIButton *PadButton(NSString *name){
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    b.titleLabel.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [b setTitle:name forState:UIControlStateNormal];[b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    b.backgroundColor=[UIColor colorWithRed:.18 green:.21 blue:.27 alpha:.91];
    b.layer.cornerRadius=11;b.layer.cornerCurve=kCACornerCurveContinuous;
    return b;
}
static UILabel *Info(NSString *text,CGFloat size){
    UILabel *l=[UILabel new];l.text=text;l.font=[UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    l.textColor=UIColor.whiteColor;l.numberOfLines=0;return l;
}

@interface XyoStick : UIView
@property(nonatomic,strong) UIView *thumb;
@property(nonatomic,copy) NSArray<XyoGameKey *> *directions;
@property(nonatomic,weak) UITouch *finger;
@end
@implementation XyoStick
- (instancetype)initWithFrame:(CGRect)frame{
    if((self=[super initWithFrame:frame])){
        self.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.39];
        self.layer.borderWidth=1.6;self.layer.borderColor=[Accent() colorWithAlphaComponent:.72].CGColor;
        self.thumb=[UIView new];self.thumb.userInteractionEnabled=NO;
        self.thumb.backgroundColor=[Accent() colorWithAlphaComponent:.86];
        self.thumb.layer.shadowOpacity=.32;self.thumb.layer.shadowRadius=6;
        [self addSubview:self.thumb];
        self.isAccessibilityElement=YES;self.accessibilityLabel=@"Cần di chuyển";
    }
    return self;
}
- (void)layoutSubviews{
    [super layoutSubviews];CGFloat r=self.bounds.size.width/2;
    self.layer.cornerRadius=r;self.thumb.bounds=CGRectMake(0,0,.78*r,.78*r);self.thumb.layer.cornerRadius=.39*r;
    if(!self.finger)self.thumb.center=CGPointMake(r,r);
}
- (void)move:(UITouch *)finger{
    CGPoint p=[finger locationInView:self];CGFloat r=self.bounds.size.width/2;
    CGFloat dx=p.x-r,dy=p.y-r,d=hypot(dx,dy);
    CGFloat factor=d>0?MIN(1,r*.61/d):1;
    self.thumb.center=CGPointMake(r+dx*factor,r+dy*factor);
    // Minecraft accepts digital movement. A dead zone and overlapping sectors
    // turn stick motion into a held key or diagonal pair, never rapid taps.
    CGFloat a=MAX(.19*r,.395*d);
    self.directions[0].keyIsDown=dy < -a; self.directions[1].keyIsDown=dx < -a;
    self.directions[2].keyIsDown=dy > a; self.directions[3].keyIsDown=dx > a;
}
- (void)stop{
    self.finger=nil;for(XyoGameKey *key in self.directions)key.keyIsDown=NO;
    self.thumb.center=CGPointMake(CGRectGetMidX(self.bounds),CGRectGetMidY(self.bounds));
}
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e{self.finger=t.anyObject;[self move:self.finger];}
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e{if(self.finger)[self move:self.finger];}
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e{[self stop];}
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e{[self stop];}
@end

@interface XyoGameOverlay ()
@property(nonatomic,strong) UILabel *meter,*chosen;
@property(nonatomic,strong) UIButton *opener,*assign;
@property(nonatomic,strong) UIView *panel,*toolbar,*slots,*shield;
@property(nonatomic,strong) XyoStick *stick;
@property(nonatomic,strong) UISegmentedControl *moveMode,*padMode,*cursorMode;
@property(nonatomic,strong) UISlider *sizeControl;
@property(nonatomic,strong) UISwitch *showMeter,*pointerSwitch;
@property(nonatomic,strong) UIView *cursor;
@property(nonatomic) NSInteger extra;
@property(nonatomic,strong) NSArray<XyoGameKey *> *keys;
@property(nonatomic,strong) NSArray<UIView *> *items;
@property(nonatomic,strong) NSArray<NSString *> *names;
@property(nonatomic,strong) NSArray<NSNumber *> *codes;
@property(nonatomic,strong) NSMutableDictionary *layout;
@property(nonatomic) NSInteger selected;
@property(nonatomic) BOOL locked,editing;
@property(nonatomic) CGPoint dragOrigin;
@property(nonatomic) CGFloat toolbarY,startToolbarY;
@property(nonatomic) NSUInteger frames;
@property(nonatomic) double lastUpdate,lastCPU;
@property(nonatomic) BOOL pending;
@property(nonatomic,strong) CADisplayLink *display;
@end

@implementation XyoGameOverlay
- (instancetype)initWithKeys:(NSArray<XyoGameKey *> *)keys slots:(UIView *)slots{
    if((self=[super initWithFrame:CGRectZero])){
        self.multipleTouchEnabled=YES;
        NSMutableArray *all=keys.mutableCopy;
        for(int i=0;i<8;i++)[all addObject:[[XyoGameKey alloc] initWithTitle:@(i+1).stringValue code:49+i]];
        keys=all;self.keys=keys;self.slots=slots;
        self.layout=[[InputPrefs() dictionaryForKey:@"gameControls.v1"] mutableCopy]?:[NSMutableDictionary dictionary];
        self.extra=MAX(0,MIN(8,[self.layout[@"count"] integerValue]));
        self.stick=[XyoStick new];self.stick.directions=[keys subarrayWithRange:NSMakeRange(0,4)];
        self.items=[(NSArray *)keys arrayByAddingObjectsFromArray:@[self.stick,slots]];
        NSMutableArray *names=[NSMutableArray array],*codes=[NSMutableArray array];
        for(XyoGameKey *key in keys){[names addObject:key.currentTitle];[codes addObject:@(key.inputCode)];}
        self.names=names;self.codes=codes;
        for(UIView *item in self.items)[self addSubview:item];
        self.meter=Info(@"",12);self.meter.numberOfLines=1;self.meter.textAlignment=NSTextAlignmentCenter;
        self.meter.font=[UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
        self.meter.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.63];self.meter.textColor=Accent();
        self.meter.layer.cornerRadius=10;self.meter.clipsToBounds=YES;
        self.meter.adjustsFontSizeToFitWidth=YES;self.meter.minimumScaleFactor=.7;
        [self addSubview:self.meter];
        self.opener=PadButton(@"Menu");self.opener.accessibilityLabel=@"Menu Xyo";
        [self.opener addTarget:self action:@selector(showMenu) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.opener];
        self.cursor=[UIView new];self.cursor.userInteractionEnabled=NO;
        CAShapeLayer *arrow=[CAShapeLayer layer];UIBezierPath *path=[UIBezierPath bezierPath];
        [path moveToPoint:CGPointZero];[path addLineToPoint:CGPointMake(3,19)];[path addLineToPoint:CGPointMake(7,13)];
        [path addLineToPoint:CGPointMake(12,20)];[path addLineToPoint:CGPointMake(15,18)];
        [path addLineToPoint:CGPointMake(10,11)];[path addLineToPoint:CGPointMake(17,10)];[path closePath];
        arrow.path=path.CGPath;arrow.strokeColor=UIColor.blackColor.CGColor;arrow.fillColor=UIColor.whiteColor.CGColor;
        arrow.lineWidth=1.3;[self.cursor.layer addSublayer:arrow];[self addSubview:self.cursor];
        self.shield=[UIView new];self.shield.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.26];
        [self addSubview:self.shield];
        UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tap:)];
        [self.shield addGestureRecognizer:tap];
        [self.shield addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)]];
        [self buildMenu];[self buildEditor];
        self.shield.hidden=self.panel.hidden=self.toolbar.hidden=YES;
        [self applyKeys];[self updateVisibility];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(background:) name:UIApplicationWillResignActiveNotification object:nil];
    }
    return self;
}
- (void)background:(NSNotification *)note{[self releaseInputs];self.lastUpdate=0;}
- (void)didMoveToWindow{
    [super didMoveToWindow];
    [self.display invalidate];self.display=nil;
    if(self.window){self.display=[CADisplayLink displayLinkWithTarget:self selector:@selector(sample:)];
        [self.display addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];}
}
- (void)presented{self.pending=YES;}
- (void)sample:(CADisplayLink *)display{
    double now=display.timestamp;
    if(self.pending){self.frames++;self.pending=NO;}
    if(!self.lastUpdate){self.lastCPU=CPUSeconds();self.lastUpdate=now;self.frames=0;return;}
    double t=now-self.lastUpdate;if(t<1)return;
    double cpu=CPUSeconds(),used=100*(cpu-self.lastCPU)/t/MAX((NSUInteger)1,NSProcessInfo.processInfo.activeProcessorCount);
    unsigned long long ram=Footprint();
    NSString *memory=ram?[NSString stringWithFormat:@"%llu MB",ram/1048576]:@"—";
    NSString *util=isfinite(used)?[NSString stringWithFormat:@"%.0f%%",MIN(100,MAX(0,used))]:@"—";
    self.meter.text=[NSString stringWithFormat:@"RAM %@    CPU %@    %.0f FPS",memory,util,self.frames/t];
    self.lastCPU=cpu;self.frames=0;self.lastUpdate=now;
}
- (BOOL)blocking{return !self.shield.hidden;}
- (UIView *)hitTest:(CGPoint)p withEvent:(UIEvent *)e{
    UIView *v=[super hitTest:p withEvent:e];return v==self?nil:v;
}
- (void)releaseInputs{
    [self.stick stop];for(XyoGameKey *key in self.keys)key.keyIsDown=NO;
}
- (void)buildMenu{
    UIView *p=[UIView new];self.panel=p;[self addSubview:p];
    p.backgroundColor=[UIColor colorWithRed:.075 green:.09 blue:.119 alpha:.98];
    p.layer.cornerRadius=22;p.layer.cornerCurve=kCACornerCurveContinuous;
    UILabel *heading=Info(@"Xyo Launcher",20);heading.font=[UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    heading.frame=CGRectMake(18,10,240,34);[p addSubview:heading];
    UIButton *done=PadButton(@"Đóng");done.frame=CGRectMake(307,7,78,40);
    [done addTarget:self action:@selector(closeMenu) forControlEvents:UIControlEventTouchUpInside];[p addSubview:done];
    self.moveMode=[[UISegmentedControl alloc] initWithItems:@[@"Mũi tên",@"Cần analog"]];
    self.moveMode.selectedSegmentIndex=[InputPrefs() boolForKey:@"gameAnalog"]?1:0;
    self.moveMode.accessibilityLabel=@"Cách di chuyển";
    self.padMode=[[UISegmentedControl alloc] initWithItems:@[@"Tự động",@"Hiện nút",@"Ẩn nút"]];
    self.padMode.selectedSegmentIndex=[InputPrefs() boolForKey:@"hideGamePad"]?2:([InputPrefs() boolForKey:@"alwaysPad"]?1:0);
    self.padMode.accessibilityLabel=@"Hiện phím cảm ứng";
    self.moveMode.frame=CGRectMake(18,55,366,34);self.padMode.frame=CGRectMake(18,97,366,34);
    for(UISegmentedControl *control in @[self.moveMode,self.padMode]){
        control.selectedSegmentTintColor=[UIColor colorWithRed:.17 green:.39 blue:.4 alpha:1];
        control.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
        [control addTarget:self action:@selector(saveModes) forControlEvents:UIControlEventValueChanged];[p addSubview:control];
    }
    UILabel *hud=Info(@"RAM, CPU và FPS",15);hud.frame=CGRectMake(18,138,132,32);[p addSubview:hud];
    self.showMeter=[UISwitch new];self.showMeter.on=![InputPrefs() boolForKey:@"hideGameMeter"];
    self.showMeter.frame=CGRectMake(158,139,52,32);self.showMeter.accessibilityLabel=hud.text;
    [self.showMeter addTarget:self action:@selector(saveModes) forControlEvents:UIControlEventValueChanged];[p addSubview:self.showMeter];
    UILabel *mouse=Info(@"Con trỏ",15);mouse.frame=CGRectMake(236,138,93,32);[p addSubview:mouse];
    self.pointerSwitch=[UISwitch new];self.pointerSwitch.frame=CGRectMake(332,139,52,32);
    self.pointerSwitch.on=[InputPrefs() boolForKey:@"gamePointer"];self.pointerSwitch.accessibilityLabel=@"Hiện con trỏ";
    [self.pointerSwitch addTarget:self action:@selector(saveModes) forControlEvents:UIControlEventValueChanged];[p addSubview:self.pointerSwitch];
    self.cursorMode=[[UISegmentedControl alloc] initWithItems:@[@"Chạm trực tiếp",@"Bàn di chuột"]];
    self.cursorMode.selectedSegmentIndex=[InputPrefs() boolForKey:@"trackpadCursor"]?1:0;
    self.cursorMode.frame=CGRectMake(18,175,366,34);self.cursorMode.accessibilityLabel=@"Cách di chuyển con trỏ";
    self.cursorMode.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.cursorMode.selectedSegmentTintColor=[UIColor colorWithRed:.17 green:.39 blue:.4 alpha:1];
    [self.cursorMode addTarget:self action:@selector(saveModes) forControlEvents:UIControlEventValueChanged];[p addSubview:self.cursorMode];
    UILabel *note=Info(@"RAM của Xyo, CPU theo tổng số lõi và số khung hình hiển thị mỗi giây.",12);
    note.frame=CGRectMake(18,211,363,36);note.textColor=[UIColor colorWithWhite:.8 alpha:1];[p addSubview:note];
    UIButton *edit=PadButton(@"Sắp xếp và gán phím");
    edit.frame=CGRectMake(18,250,366,44);edit.backgroundColor=Accent();
    [edit setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    [edit addTarget:self action:@selector(editLayout) forControlEvents:UIControlEventTouchUpInside];[p addSubview:edit];
}
- (void)saveModes{
    [self releaseInputs];
    [InputPrefs() setBool:self.moveMode.selectedSegmentIndex==1 forKey:@"gameAnalog"];
    [InputPrefs() setBool:self.padMode.selectedSegmentIndex==2 forKey:@"hideGamePad"];
    [InputPrefs() setBool:self.padMode.selectedSegmentIndex==1 forKey:@"alwaysPad"];
    if(self.cursorMode.selectedSegmentIndex==1 && ![InputPrefs() boolForKey:@"trackpadCursor"])self.pointerSwitch.on=YES;
    [InputPrefs() setBool:self.cursorMode.selectedSegmentIndex==1 forKey:@"trackpadCursor"];
    [InputPrefs() setBool:self.pointerSwitch.on forKey:@"gamePointer"];
    [InputPrefs() setBool:!self.showMeter.on forKey:@"hideGameMeter"];
    [self updateVisibility];
}
- (void)showMenu{
    [self releaseInputs];if(self.resetKeys)self.resetKeys();
    self.shield.hidden=self.panel.hidden=NO;self.toolbar.hidden=YES;
    self.editing=NO;[self updateVisibility];
}
- (void)closeMenu{
    [self releaseInputs];self.editing=NO;self.shield.hidden=self.panel.hidden=self.toolbar.hidden=YES;
    [self updateVisibility];[self.superview becomeFirstResponder];
}
- (void)updateVisibility{
    BOOL shown=self.editing || self.padMode.selectedSegmentIndex==1 ||
        (self.locked && self.padMode.selectedSegmentIndex==0);
    BOOL analog=self.moveMode.selectedSegmentIndex==1;
    self.stick.hidden=!shown||!analog;self.slots.hidden=!shown;
    for(NSUInteger i=0;i<self.keys.count;i++)self.keys[i].hidden=!shown || (i<4 && analog) || i>=self.keys.count-8+self.extra;
    self.meter.hidden=self.editing||!self.showMeter.on;
    self.opener.hidden=self.editing;
    [self.superview setNeedsLayout];
}
- (void)buildEditor{
    self.toolbar=[UIView new];[self addSubview:self.toolbar];
    self.toolbar.backgroundColor=[UIColor colorWithRed:.08 green:.10 blue:.14 alpha:.98];self.toolbar.layer.cornerRadius=15;
    UIButton *plus=PadButton(@"+");UIButton *minus=PadButton(@"−");
    plus.accessibilityLabel=@"Thêm nút";minus.accessibilityLabel=@"Xóa nút thêm gần nhất";
    [plus addTarget:self action:@selector(addKey) forControlEvents:UIControlEventTouchUpInside];
    [minus addTarget:self action:@selector(removeKey) forControlEvents:UIControlEventTouchUpInside];
    plus.frame=CGRectMake(198,5,40,40);minus.frame=CGRectMake(242,5,40,40);
    [self.toolbar addSubview:plus];[self.toolbar addSubview:minus];
    self.chosen=Info(@"Kéo nút",13);
    self.chosen.userInteractionEnabled=YES;
    self.chosen.accessibilityLabel=@"Kéo thanh công cụ lên hoặc xuống";
    [self.chosen addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moveTools:)]];
    [self.chosen addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(swapEdge)]];
    self.chosen.frame=CGRectMake(12,4,94,44);[self.toolbar addSubview:self.chosen];
    self.assign=PadButton(@"Gán phím");self.assign.frame=CGRectMake(104,5,90,40);
    self.assign.showsMenuAsPrimaryAction=YES;[self.toolbar addSubview:self.assign];
    self.sizeControl=[UISlider new];self.sizeControl.minimumValue=.75;self.sizeControl.maximumValue=1.6;
    self.sizeControl.frame=CGRectMake(289,4,91,44);self.sizeControl.accessibilityLabel=@"Kích thước nút";
    self.sizeControl.minimumTrackTintColor=Accent();
    [self.sizeControl addTarget:self action:@selector(resizeKey) forControlEvents:UIControlEventValueChanged];
    [self.toolbar addSubview:self.sizeControl];
    UIButton *reset=PadButton(@"Đặt lại");reset.frame=CGRectMake(389,5,70,40);
    [reset addTarget:self action:@selector(resetLayout) forControlEvents:UIControlEventTouchUpInside];[self.toolbar addSubview:reset];
    UIButton *finish=PadButton(@"Xong");finish.frame=CGRectMake(465,5,62,40);
    [finish setTitleColor:Accent() forState:UIControlStateNormal];
    [finish addTarget:self action:@selector(finishLayout) forControlEvents:UIControlEventTouchUpInside];[self.toolbar addSubview:finish];
}
- (void)applyKeys{
    for(NSUInteger i=0;i<self.keys.count;i++){
        XyoGameKey *key=self.keys[i];
        NSDictionary *setting=self.layout[@(i).stringValue];
        key.inputCode=[setting[@"code"] intValue]?:self.codes[i].intValue;
        NSString *name=setting[@"title"]?:self.names[i];
        if(i<4 && !setting[@"title"])name=@[@"↑",@"←",@"↓",@"→"][i];
        key.titleLabel.font=[UIFont systemFontOfSize:i<4 && !setting[@"title"]?24:14 weight:UIFontWeightSemibold];
        key.titleLabel.adjustsFontSizeToFitWidth=YES;key.titleLabel.minimumScaleFactor=.67;
        [key setTitle:name forState:UIControlStateNormal];key.accessibilityLabel=name;
    }
}
- (void)moveTools:(UIPanGestureRecognizer *)gesture{
    if(gesture.state==UIGestureRecognizerStateBegan)self.startToolbarY=self.toolbar.center.y;
    CGRect safe=UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets);
    CGFloat y=self.startToolbarY+[gesture translationInView:self].y-safe.origin.y;
    self.toolbarY=MAX(28,MIN(safe.size.height-28,y));[self.superview setNeedsLayout];
}
- (void)swapEdge{
    CGFloat h=UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets).size.height;
    self.toolbarY=self.toolbarY<h/2?h-28:28;[self.superview setNeedsLayout];
}
- (void)editLayout{
    self.toolbarY=0;
    [self releaseInputs];self.editing=YES;self.panel.hidden=YES;
    self.shield.hidden=self.toolbar.hidden=NO;
    [self updateVisibility];[self selectControl:4];
}
- (NSMutableDictionary *)current{
    NSString *name=@(self.selected).stringValue;
    NSMutableDictionary *entry=[self.layout[name] mutableCopy]?:[NSMutableDictionary dictionary];
    self.layout[name]=entry;return entry;
}
- (void)selectControl:(NSInteger)index{
    if(index<0 || index>=(NSInteger)self.items.count)return;
    self.selected=index;
    BOOL button=index<(NSInteger)self.keys.count;
    NSString *name=button?self.keys[index].currentTitle:(self.items[index]==self.stick?@"Analog":@"Ô đồ");
    self.chosen.text=[@"Kéo · " stringByAppendingString:name];
    self.sizeControl.value=[self.current[@"scale"] floatValue]?:1;
    self.assign.enabled=button;
    if(button){
        NSMutableArray *actions=[NSMutableArray array];
        __weak XyoGameOverlay *weak=self;
        NSArray *names=@[@"W",@"A",@"S",@"D",@"Nhảy",@"Cúi",@"Chạy",@"Đào",@"Dùng",@"Túi",@"F",@"Q",@"T",@"Tab",@"F3",@"F5",@"Esc",@"Enter",@"1",@"2",@"3",@"4",@"5",@"6",@"7",@"8",@"9"];
        int codes[]={87,65,83,68,32,340,341,-1,-2,69,70,81,84,258,292,294,256,257,49,50,51,52,53,54,55,56,57};
        for(NSUInteger i=0;i<names.count;i++){
            NSString *label=names[i];int code=codes[i];
            UIAction *a=[UIAction actionWithTitle:label image:nil identifier:nil handler:^(UIAction *action){
                XyoGameOverlay *owner=weak;if(!owner || owner.selected!=index)return;
                NSMutableDictionary *entry=owner.current;entry[@"code"]=@(code);entry[@"title"]=label;
                [owner applyKeys];[owner selectControl:index];
            }];
            a.state=self.keys[index].inputCode==code?UIMenuElementStateOn:UIMenuElementStateOff;
            [actions addObject:a];
        }
        self.assign.menu=[UIMenu menuWithTitle:@"Chọn thao tác" children:actions];
    }
    [self.superview setNeedsLayout];
}
- (void)resizeKey{self.current[@"scale"]=@(self.sizeControl.value);[self.superview setNeedsLayout];}
- (void)resetLayout{self.extra=0;[self.layout removeAllObjects];[self applyKeys];[self updateVisibility];[self selectControl:4];}
- (void)finishLayout{
    [InputPrefs() setObject:self.layout forKey:@"gameControls.v1"];
    if(self.padMode.selectedSegmentIndex==2){self.padMode.selectedSegmentIndex=0;[self saveModes];}
    [self closeMenu];if(self.editorDidFinish)self.editorDidFinish();
}
- (void)addKey{
    if(self.extra>=8)return;
    [self releaseInputs];self.extra++;self.layout[@"count"]=@(self.extra);
    self.toolbarY=0;[self updateVisibility];[self selectControl:self.keys.count-8+self.extra-1];
}
- (void)removeKey{
    if(self.extra<1)return;
    NSString *identifier=@(self.keys.count-8+self.extra-1).stringValue;
    [self.layout removeObjectForKey:identifier];self.extra--;self.layout[@"count"]=@(self.extra);
    [self applyKeys];[self updateVisibility];[self selectControl:4];
}
- (NSInteger)hitIndex:(CGPoint)p{
    for(NSInteger i=self.items.count-1;i>=0;i--){
        UIView *v=self.items[i];if(!v.hidden && CGRectContainsPoint(v.frame,p))return i;
    }
    return -1;
}
- (void)tap:(UITapGestureRecognizer *)tap{
    if(!self.editing){[self closeMenu];return;}
    [self selectControl:[self hitIndex:[tap locationInView:self]]];
}
- (void)drag:(UIPanGestureRecognizer *)drag{
    if(!self.editing)return;
    CGPoint delta=[drag translationInView:self];
    if(drag.state==UIGestureRecognizerStateBegan){
        CGPoint p=[drag locationInView:self];p.x-=delta.x;p.y-=delta.y;
        NSInteger index=[self hitIndex:p];
        self.dragOrigin=CGPointMake(-1,-1);
        if(index<0)return;
        [self selectControl:index];self.dragOrigin=self.items[index].center;
    }
    if(self.dragOrigin.x<0)return;
    CGRect safe=UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets);
    NSMutableDictionary *entry=self.current;
    entry[@"x"]=@(MAX(0,MIN(1,(self.dragOrigin.x+delta.x-safe.origin.x)/MAX(1,safe.size.width))));
    entry[@"y"]=@(MAX(0,MIN(1,(self.dragOrigin.y+delta.y-safe.origin.y)/MAX(1,safe.size.height))));
    [self.superview setNeedsLayout];
}
- (void)pointTo:(CGPoint)point{if(!self.locked)self.cursor.center=point;}
- (void)updateWithFrames:(const CGRect *)frames count:(NSUInteger)count slots:(CGRect)slots locked:(BOOL)locked{
    if(self.locked!=locked){self.locked=locked;[self updateVisibility];}
    CGRect safe=UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets);
    CGFloat cx=CGRectGetMidX(safe),cy=CGRectGetMidY(safe),x=safe.origin.x,y=safe.origin.y;
    self.shield.frame=self.bounds;
    self.panel.bounds=CGRectMake(0,0,402,304);self.panel.center=CGPointMake(cx,cy);
    self.toolbar.bounds=CGRectMake(0,0,534,50);
    self.toolbar.transform=CGAffineTransformMakeScale(MIN(1,safe.size.width/540),MIN(1,safe.size.width/540));self.toolbar.center=CGPointMake(cx,y+MAX(28,MIN(safe.size.height-28,self.toolbarY)));
    self.opener.frame=CGRectMake(x+58,y+5,60,44);
    CGFloat w=MAX(180,MIN(278,safe.size.width-342));
    self.meter.frame=CGRectMake(cx-w/2-22,y+9,w,31);
    if(locked || CGPointEqualToPoint(self.cursor.center,CGPointZero))self.cursor.center=CGPointMake(cx,cy);
    self.cursor.hidden=self.editing || !self.pointerSwitch.on;
    for(NSUInteger i=0;i<self.items.count;i++){
        UIView *v=self.items[i];CGRect box;
        if(i<count)box=frames[i];
        else if(v==self.slots)box=slots;
        else if(v==self.stick){
            CGFloat side=MIN(138,safe.size.width*.245);
            box=CGRectMake(CGRectGetMinX(frames[1])+3,CGRectGetMaxY(frames[1])-side,side,side);
        }else{
            NSInteger n=i-count;
            box=CGRectMake(cx-104+(n%4)*53,cy-49+(n/4)*53,49,49);
        }
        NSDictionary *option=self.layout[@(i).stringValue];
        CGFloat scale=[option[@"scale"] doubleValue]?:1;
        CGFloat width=MIN(safe.size.width,MAX(36,box.size.width*scale));
        CGFloat height=MIN(safe.size.height,MAX(36,box.size.height*scale));
        CGFloat mx=option[@"x"]?x+[option[@"x"] doubleValue]*safe.size.width:CGRectGetMidX(box);
        CGFloat my=option[@"y"]?y+[option[@"y"] doubleValue]*safe.size.height:CGRectGetMidY(box);
        CGFloat left=MIN(CGRectGetMaxX(safe)-width,MAX(x,mx-width/2));
        CGFloat top=MIN(CGRectGetMaxY(safe)-height,MAX(y,my-height/2));
        if(top<y+50 && left<x+121)top=y+51;
        v.frame=CGRectIntegral(CGRectMake(left,top,width,height));
        if(v!=self.stick)v.layer.borderWidth=self.editing && i==(NSUInteger)self.selected?2:1;
        v.layer.borderColor=(self.editing && i==(NSUInteger)self.selected?Accent():[UIColor.whiteColor colorWithAlphaComponent:.37]).CGColor;
    }
    // Choose a free strip once when entering edit mode. Never follow the
    // selected key while it is being dragged. The caption is also a handle.
    if(self.editing && self.toolbarY==0 && safe.size.height>100 && safe.size.width>200){
        CGFloat best=CGFLOAT_MAX;
        for(CGFloat candidate=28;candidate<=safe.size.height-28;candidate+=8){
            CGFloat score=candidate*.005;
            CGRect strip=CGRectMake(cx-self.toolbar.frame.size.width/2,y+candidate-28,self.toolbar.frame.size.width,56);
            for(UIView *v in self.items)if(!v.hidden){
                CGRect overlap=CGRectIntersection(strip,v.frame);
                if(!CGRectIsNull(overlap))score+=overlap.size.width*overlap.size.height;
            }
            if(score<best){best=score;self.toolbarY=candidate;}
        }
        self.toolbar.center=CGPointMake(cx,y+self.toolbarY);
    }
}
@end
