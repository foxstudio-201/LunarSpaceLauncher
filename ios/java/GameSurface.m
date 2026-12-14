#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <os/lock.h>
#include <stdatomic.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>

extern void XyoMovePointer(void *,double,double,int,int);
#include "GameKeys.h"
extern void XyoSendKey(void *,int,int,int);
extern void XyoSendCharacter(void *,unsigned,int);

typedef struct {double x,y; int mouse,key,down,mods;unsigned character;} Event;
static Event events[256];
static unsigned readIndex,writeIndex;
static os_unfair_lock inputLock=OS_UNFAIR_LOCK_INIT;
static _Atomic(void *) activeWindow;
static atomic_bool busy;
static void Push(Event e){
    os_unfair_lock_lock(&inputLock);
    if(writeIndex-readIndex<256)events[writeIndex++%256]=e;
    os_unfair_lock_unlock(&inputLock);
}
void XyoWaitInput(double duration){if(duration>0)usleep((useconds_t)(MIN(duration,.05)*1e6));}
void XyoReadInput(void){
    for(;;){
        os_unfair_lock_lock(&inputLock);
        if(readIndex==writeIndex){os_unfair_lock_unlock(&inputLock);return;}
        Event e=events[readIndex++%256];
        os_unfair_lock_unlock(&inputLock);
        void *window=atomic_load(&activeWindow);
        if(!window)continue;
        if(e.character)XyoSendCharacter(window,e.character,e.mods);
        else if(e.key)XyoSendKey(window,e.key,e.down,e.mods);
        else XyoMovePointer(window,e.x,e.y,e.mouse,e.down);
    }
}

#import "GameOverlay.h"
@implementation XyoGameKey
- (instancetype)initWithTitle:(NSString *)title code:(int)code {
    if((self=[super initWithFrame:CGRectZero])){
        _inputCode=code;
        [self setTitle:title forState:UIControlStateNormal];
        self.titleLabel.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        self.layer.borderWidth=1.0;self.layer.borderColor=[UIColor.whiteColor colorWithAlphaComponent:.35].CGColor;
        self.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.44];
        self.layer.cornerRadius=12;
        [self addTarget:self action:@selector(press) forControlEvents:UIControlEventTouchDown|UIControlEventTouchDragEnter];
        [self addTarget:self action:@selector(releaseInput) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside|UIControlEventTouchDragExit|UIControlEventTouchCancel];
    }
    return self;
}
- (void)setKeyIsDown:(BOOL)keyIsDown {
    if(_keyIsDown==keyIsDown)return;
    _keyIsDown=keyIsDown;
    self.backgroundColor=keyIsDown?[UIColor colorWithRed:.11 green:.47 blue:.52 alpha:.85]:[UIColor.blackColor colorWithAlphaComponent:.44];
    if(_inputCode>0)Push((Event){.key=_inputCode,.down=keyIsDown});
    else Push((Event){.mouse=-_inputCode-1,.down=keyIsDown});
}
- (void)press{self.keyIsDown=YES;}
- (void)releaseInput{self.keyIsDown=NO;}
@end

static atomic_bool pointerLocked;
void XyoPointerLock(void *window,int locked){
    if(window==atomic_load(&activeWindow))atomic_store(&pointerLocked,locked!=0);
}

static void TypeCharacters(NSString *text,int mods){
    for(NSUInteger i=0;i<text.length;i++){
        unichar c=[text characterAtIndex:i];unsigned value=c;
        if(CFStringIsSurrogateHighCharacter(c) && i+1<text.length &&
            CFStringIsSurrogateLowCharacter([text characterAtIndex:i+1]))
            value=CFStringGetLongCharacterForSurrogatePair(c,[text characterAtIndex:++i]);
        if(value>=32 && value!=127 && !(value>=0xd800&&value<=0xdfff))
            Push((Event){.mods=mods,.character=value});
    }
}
static void SendTap(int key){Push((Event){.key=key,.down=1});Push((Event){.key=key});}
@interface XyoTypingView : UIView <UIKeyInput>
@end
@implementation XyoTypingView
- (BOOL)canBecomeFirstResponder{return YES;}
- (BOOL)hasText{return YES;}
- (void)deleteBackward{SendTap(259);}
- (void)insertText:(NSString *)text{
    if([text isEqual:@"\n"]){SendTap(257);[self.superview becomeFirstResponder];}
    else TypeCharacters(text,0);
}
- (UIView *)inputAccessoryView{
    UIToolbar *bar=[UIToolbar new];[bar sizeToFit];
    bar.items=@[[[UIBarButtonItem alloc] initWithTitle:@"Đóng bàn phím" style:UIBarButtonItemStyleDone target:self action:@selector(done)]];
    return bar;
}
- (void)done{[self.superview becomeFirstResponder];}
@end

@interface XyoGameSurface : UIView
@property(nonatomic,strong) CALayer *picture;
@property(nonatomic) CGSize resolution;
@property(nonatomic,copy) NSArray<XyoGameKey *> *keys;
@property(nonatomic,weak) UITouch *drag;
@property(nonatomic) BOOL inGame,leftHand,invertY;
@property(nonatomic,strong) XyoGameOverlay *overlay;
@property(nonatomic) CGPoint pointer,anchor;
@property(nonatomic) BOOL initializedPointer,moved,holding;
@property(nonatomic,weak) UITouch *trackFinger;
@property(nonatomic) NSUInteger trackingSession;
@property(nonatomic) BOOL layoutOnly;
@property(nonatomic) double sensitivity;
@property(nonatomic,strong) XyoTypingView *typing;
@property(nonatomic,strong) UIButton *typeButton;
@property(nonatomic,strong) UIStackView *slots;
@property(nonatomic,strong) NSMutableIndexSet *heldKeys;
@end
@implementation XyoGameSurface
- (instancetype)initWithFrame:(CGRect)bounds {
    if((self=[super initWithFrame:bounds])){
        self.backgroundColor=UIColor.blackColor;
        self.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        self.multipleTouchEnabled=YES;
        self.heldKeys=[NSMutableIndexSet indexSet];
        NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
        self.sensitivity=([prefs integerForKey:@"sensitivity"]?:100)*.022;
        self.leftHand=[prefs boolForKey:@"leftHand"];self.invertY=[prefs boolForKey:@"invertY"];
        self.picture=[CALayer layer];
        self.picture.affineTransform=CGAffineTransformMakeScale(1,-1);
        [self.layer addSublayer:self.picture];
        NSMutableArray *pad=[NSMutableArray array];
        NSArray *titles=@[@"W",@"A",@"S",@"D",@"Nhảy",@"Đào",@"Dùng",@"Túi",@"Cúi",@"Chạy",@"F5",@"Q",@"F",@"Chat"];
        int codes[]={87,65,83,68,32,-1,-2,69,340,341,294,81,70,84};
        for(NSUInteger i=0;i<titles.count;i++){
            XyoGameKey *key=[[XyoGameKey alloc] initWithTitle:titles[i] code:codes[i]];
            key.hidden=YES;[self addSubview:key];[pad addObject:key];
        }
        self.typing=[[XyoTypingView alloc] initWithFrame:CGRectMake(0,0,1,1)];
        [self addSubview:self.typing];
        self.typeButton=[UIButton buttonWithType:UIButtonTypeSystem];
        [self.typeButton setTitle:@"Aa" forState:UIControlStateNormal];
        self.typeButton.accessibilityLabel=@"Bàn phím trên màn hình";
        self.typeButton.tintColor=UIColor.whiteColor;
        self.typeButton.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.48];
        self.typeButton.layer.cornerRadius=11;
        [self.typeButton addTarget:self action:@selector(showKeyboard) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:self.typeButton];
        self.slots=[UIStackView new];self.slots.hidden=YES;
        self.slots.distribution=UIStackViewDistributionFillEqually;
        for(int i=1;i<=9;i++){
            UIButton *slot=[UIButton buttonWithType:UIButtonTypeSystem];
            [slot setTitle:@(i).stringValue forState:UIControlStateNormal];
            slot.tintColor=UIColor.whiteColor;
            slot.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.33];
            [slot addAction:[UIAction actionWithHandler:^(UIAction *a){SendTap('0'+i);}] forControlEvents:UIControlEventTouchUpInside];
            [self.slots addArrangedSubview:slot];
        }
        self.slots.layer.cornerRadius=12;self.slots.clipsToBounds=YES;
        [self addSubview:self.slots];
        self.keys=pad;
        self.overlay=[[XyoGameOverlay alloc] initWithKeys:pad slots:self.slots];
        __weak XyoGameSurface *weak=self;
        self.overlay.resetKeys=^{[weak resetInput:nil];[weak becomeFirstResponder];};
        [self addSubview:self.overlay];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resetInput:) name:UIApplicationWillResignActiveNotification object:nil];
        UIButton *escape=[UIButton buttonWithType:UIButtonTypeSystem];
        [escape setTitle:@"Esc" forState:UIControlStateNormal];escape.tintColor=UIColor.whiteColor;
        escape.layer.cornerRadius=11;escape.backgroundColor=[UIColor.blackColor colorWithAlphaComponent:.5];
        escape.translatesAutoresizingMaskIntoConstraints=NO;
        [escape addTarget:self action:@selector(escape) forControlEvents:UIControlEventTouchUpInside];
        [self insertSubview:escape belowSubview:self.overlay];
        [NSLayoutConstraint activateConstraints:@[
            [escape.leadingAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.leadingAnchor constant:5],
            [escape.topAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.topAnchor constant:5],
            [escape.widthAnchor constraintEqualToConstant:48],[escape.heightAnchor constraintEqualToConstant:44]]];
    }
    return self;
}
- (BOOL)canBecomeFirstResponder{return YES;}
- (void)didMoveToWindow{
    [super didMoveToWindow];
    if(self.window)[self becomeFirstResponder];
    else [self resetInput:nil];
}
- (void)showKeyboard{[self.typing becomeFirstResponder];}
- (BOOL)sendPress:(UIPress *)press down:(BOOL)down{
    if(self.overlay.blocking||self.layoutOnly)return YES;
    UIKey *physical=press.key;
    if(!physical)return NO;
    int key=XyoGLFWKey((unsigned)physical.keyCode);
    UIKeyModifierFlags flags=physical.modifierFlags;
    int mods=((flags&UIKeyModifierShift)?1:0)|((flags&UIKeyModifierControl)?2:0)|
             ((flags&UIKeyModifierAlternate)?4:0)|((flags&UIKeyModifierCommand)?8:0);
    if(key){
        if(down)[self.heldKeys addIndex:key];else [self.heldKeys removeIndex:key];
        Push((Event){.key=key,.down=down,.mods=mods});
    }
    if(down && !self.inGame && !(mods&10) && (key<256 || (key>=320&&key<=334)))
        TypeCharacters(physical.characters,mods);
    return key!=0;
}
- (void)pressesBegan:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)e{
    BOOL used=NO;
    for(UIPress *p in presses)used|=[self sendPress:p down:YES];
    if(!used)[super pressesBegan:presses withEvent:e];
}
- (void)pressesEnded:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)e{
    BOOL used=NO;
    for(UIPress *p in presses)used|=[self sendPress:p down:NO];
    if(!used)[super pressesEnded:presses withEvent:e];
}
- (void)pressesCancelled:(NSSet<UIPress *> *)presses withEvent:(UIPressesEvent *)e{
    [self resetInput:nil];[super pressesCancelled:presses withEvent:e];
}
- (void)resetInput:(NSNotification *)notification{
    self.trackFinger=nil;self.trackingSession++;
    if(self.holding){Push((Event){self.pointer.x,self.pointer.y,0,0,0});self.holding=NO;}
    [self.overlay releaseInputs];
    [self.heldKeys enumerateIndexesUsingBlock:^(NSUInteger key,BOOL *stop){Push((Event){.key=(int)key});}];
    [self.heldKeys removeAllIndexes];self.drag=nil;
}
- (void)syncInputMode {
    BOOL captured=atomic_load(&pointerLocked);
    if(captured==_inGame)return;
    _inGame=captured;self.initializedPointer=NO;
    if(captured && self.typing.isFirstResponder)[self becomeFirstResponder];
    self.typeButton.hidden=captured;
    [self setNeedsLayout];
    [self resetInput:nil];

}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect safe=UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets);
    CGFloat left=CGRectGetMinX(safe)+10,bottom=CGRectGetMaxY(safe)-55,right=CGRectGetMaxX(safe)-10;
    self.typeButton.frame=CGRectMake(right-48,CGRectGetMinY(safe)+55,48,44);
    CGFloat slotWidth=MIN(360,CGRectGetWidth(safe)-326);
    CGRect slotRect=CGRectMake(CGRectGetMidX(safe)-slotWidth/2,bottom-10,slotWidth,38);
    CGRect rects[]={
        { {left+51,bottom-51},{47,47} },{ {left,bottom},{47,47} },
        { {left+51,bottom},{47,47} },{ {left+102,bottom},{47,47} },
        { {right-68,bottom},{68,47} },{ {right-140,bottom-51},{68,47} },
        { {right-68,bottom-51},{68,47} },{ {right-68,CGRectGetMinY(safe)+5},{68,44} },
        { {right-140,bottom},{68,47} },{ {left,bottom-51},{47,47} },
        { {left,CGRectGetMinY(safe)+53},{46,44} },{ {right-117,CGRectGetMinY(safe)+5},{45,44} },
        { {right-166,CGRectGetMinY(safe)+5},{45,44} },{ {left+50,CGRectGetMinY(safe)+53},{55,44} }};
    for(NSUInteger i=0;i<self.keys.count;i++){
        CGRect rect=rects[i];
        if(self.leftHand && i<10 && i!=7){
            rect.origin.x+=i<4||i==9?right-left-149:-(right-left-140);
        }
        rects[i]=rect;
    }
    self.overlay.frame=self.bounds;
    if(self.layoutOnly)self.typeButton.hidden=YES;
    [self.overlay updateWithFrames:rects count:self.keys.count slots:slotRect locked:self.inGame];

    CGFloat w=self.resolution.width,h=self.resolution.height;if(w<=0||h<=0)return;
    CGFloat scale=MIN(self.bounds.size.width/w,self.bounds.size.height/h);
    self.picture.bounds=CGRectMake(0,0,scale*w,scale*h);
    self.picture.position=CGPointMake(CGRectGetMidX(self.bounds),CGRectGetMidY(self.bounds));
}
- (void)escape{if(self.layoutOnly){[(UIViewController *)self.nextResponder dismissViewControllerAnimated:YES completion:nil];return;}Push((Event){.key=256,.down=1});Push((Event){.key=256});}
- (void)track:(UITouch *)t point:(CGPoint)p frame:(CGRect)f button:(int)button down:(int)down{
    if(!self.initializedPointer){
        self.pointer=CGPointMake(self.resolution.width/2,self.resolution.height/2);self.initializedPointer=YES;
    }
    if(button==0 && down){
        if(self.trackFinger)return;
        self.trackFinger=t;self.anchor=p;self.moved=NO;
        NSUInteger session=++self.trackingSession;
        __weak XyoGameSurface *weak=self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            XyoGameSurface *v=weak;
            if(v && v.trackingSession==session && v.trackFinger && !v.moved && !v.overlay.blocking){
                v.holding=YES;Push((Event){v.pointer.x,v.pointer.y,0,0,1});
            }
        });
    }else if(self.trackFinger==t && button<0){
        CGPoint q=[t previousLocationInView:self];
        if(hypot(p.x-self.anchor.x,p.y-self.anchor.y)>4)self.moved=YES;
        double factor=self.sensitivity/2.2;
        self.pointer=CGPointMake(MAX(0,MIN(self.resolution.width-1,self.pointer.x+(p.x-q.x)*self.resolution.width/f.size.width*factor)),
                                  MAX(0,MIN(self.resolution.height-1,self.pointer.y+(p.y-q.y)*self.resolution.height/f.size.height*factor)));
        Push((Event){self.pointer.x,self.pointer.y,-1,0,0});
    }else if(self.trackFinger==t && button==0){
        BOOL click=!self.moved && !self.holding && t.phase!=UITouchPhaseCancelled;
        if(click)Push((Event){self.pointer.x,self.pointer.y,0,0,1});
        if(click||self.holding)Push((Event){self.pointer.x,self.pointer.y,0,0,0});
        self.trackFinger=nil;self.holding=NO;self.trackingSession++;
    }
    [self.overlay pointTo:CGPointMake(f.origin.x+self.pointer.x*f.size.width/self.resolution.width,
                                    f.origin.y+self.pointer.y*f.size.height/self.resolution.height)];
}
- (void)touch:(UITouch *)t mouse:(int)button down:(int)down {
    if(self.overlay.blocking || self.layoutOnly)return;
    if(self.inGame){
        if(button>=0){
            if(down && !self.drag)self.drag=t;
            if(!down && self.drag==t)self.drag=nil;
        }else if(self.drag==t){
            CGPoint p=[t locationInView:self],q=[t previousLocationInView:self];
            Push((Event){(p.x-q.x)*self.sensitivity,(p.y-q.y)*self.sensitivity*(self.invertY?-1:1),-1,0,0});
        }
        return;
    }
    CGPoint p=[t locationInView:self];CGRect f=self.picture.frame;
    if(f.size.width<=0||f.size.height<=0)return;
    if([NSUserDefaults.standardUserDefaults boolForKey:@"trackpadCursor"]){
        [self track:t point:p frame:f button:button down:down];return;
    }
    [self.overlay pointTo:p];
    double x=(p.x-f.origin.x)*self.resolution.width/f.size.width;
    double y=(p.y-f.origin.y)*self.resolution.height/f.size.height;
    self.pointer=CGPointMake(x,y);self.initializedPointer=YES;
    Push((Event){x,y,button,0,down});
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event{[self touch:touches.anyObject mouse:0 down:1];}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event{[self touch:touches.anyObject mouse:-1 down:0];}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event{[self touch:touches.anyObject mouse:0 down:0];}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event{[self touch:touches.anyObject mouse:0 down:0];}
@end

// Load this same editor without a JVM, a Minecraft world or an OpenGL context.
@interface XyoLayoutEditor : UIViewController
@property(nonatomic,copy) void (^saved)(void);
@end
@implementation XyoLayoutEditor
- (void)loadView{
    XyoGameSurface *v=[[XyoGameSurface alloc] initWithFrame:CGRectZero];
    v.layoutOnly=YES;v.backgroundColor=[UIColor colorWithRed:.071 green:.094 blue:.13 alpha:1];
    self.view=v;
    __weak XyoLayoutEditor *weak=self;
    v.overlay.editorDidFinish=^{
        XyoLayoutEditor *e=weak;if(!e)return;
        [e dismissViewControllerAnimated:YES completion:e.saved];
    };
    [v.overlay editLayout];
}
- (BOOL)prefersHomeIndicatorAutoHidden{return YES;}
- (UIInterfaceOrientationMask)supportedInterfaceOrientations{return UIInterfaceOrientationMaskLandscape;}
@end

__attribute__((visibility("default")))
void XyoEditControls(UIViewController *from,void (^saved)(void)){
    XyoLayoutEditor *editor=[XyoLayoutEditor new];editor.saved=saved;
    editor.modalPresentationStyle=UIModalPresentationFullScreen;
    [from presentViewController:editor animated:YES completion:nil];
}

static XyoGameSurface *surface;
static atomic_bool probing;
#define GLFW_INCLUDE_NONE
#include <GLFW/glfw3.h>
// Some Zink features are not exposed by Metal. Only use the compatibility
// profile after a real GLSL 150 render and a successful framebuffer readback.
static const char *CheckShader(void){
#define GL_PROC(type,name,parameters) type (*name)parameters=(void *)glfwGetProcAddress(#name); if(!name)return "[XYO-G407] Missing " #name
    GL_PROC(unsigned,glCreateShader,(unsigned));
    GL_PROC(void,glShaderSource,(unsigned,int,const char *const *,const int *));
    GL_PROC(void,glCompileShader,(unsigned));
    GL_PROC(void,glGetShaderiv,(unsigned,unsigned,int *));
    GL_PROC(void,glGetShaderInfoLog,(unsigned,int,int *,char *));
    GL_PROC(unsigned,glCreateProgram,(void));
    GL_PROC(void,glAttachShader,(unsigned,unsigned));
    GL_PROC(void,glLinkProgram,(unsigned));
    GL_PROC(void,glGetProgramiv,(unsigned,unsigned,int *));
    GL_PROC(void,glUseProgram,(unsigned));
    GL_PROC(void,glGenVertexArrays,(int,unsigned *));
    GL_PROC(void,glBindVertexArray,(unsigned));
    GL_PROC(void,glViewport,(int,int,int,int));
    GL_PROC(void,glDrawArrays,(unsigned,int,int));
    GL_PROC(void,glReadPixels,(int,int,int,int,unsigned,unsigned,void *));
    GL_PROC(unsigned,glGetError,(void));
#undef GL_PROC
    static char failure[320];
    const char *src[]={
        "#version 150\nvoid main(){vec2 v=vec2((gl_VertexID<<1)&2,gl_VertexID&2);gl_Position=vec4(v*2.-1.,0.,1.);}",
        "#version 150\nout vec4 color;void main(){color=vec4(0.25,0.5,0.75,1.);}"};
    unsigned prog=glCreateProgram();
    int ok=0;
    for(int i=0;i<2;i++){
        unsigned stage=glCreateShader(i?0x8b30:0x8b31);
        glShaderSource(stage,1,&src[i],NULL);
        glCompileShader(stage);
        glGetShaderiv(stage,0x8b81,&ok);
        if(!ok){
            char info[220]={0};
            glGetShaderInfoLog(stage,sizeof(info)-1,NULL,info);
            snprintf(failure,sizeof failure,"[XYO-G408] GLSL 150 stage %d failed: %s",i,info);
            return failure;
        }
        glAttachShader(prog,stage);
    }
    glLinkProgram(prog);
    glGetProgramiv(prog,0x8b82,&ok);
    if(!ok)return "[XYO-G409] GLSL 150 link failed";
    glUseProgram(prog);
    unsigned vao=0;
    glGenVertexArrays(1,&vao);glBindVertexArray(vao);
    glViewport(0,0,128,96);
    glDrawArrays(4,0,3);
    unsigned char pixel[4]={0};
    glReadPixels(64,48,1,1,0x1908,0x1401,pixel);
    unsigned err=glGetError();
    if(err || abs(pixel[0]-64)>2 || abs(pixel[1]-128)>2 || abs(pixel[2]-191)>2){
        snprintf(failure,sizeof failure,"[XYO-G410] GLSL readback failed GL %x RGB %d %d %d",err,pixel[0],pixel[1],pixel[2]);
        return failure;
    }
    return NULL;
}
const char *XyoCheckContext(void){
    static char report[512];
    atomic_store(&probing,true);
    if(!glfwInit()){
        atomic_store(&probing,false);
        return "[XYO-G402] glfwInit failed";
    }
    glfwWindowHint(GLFW_CLIENT_API,GLFW_OPENGL_API);
    glfwWindowHint(GLFW_CONTEXT_VERSION_MAJOR,3);
    glfwWindowHint(GLFW_CONTEXT_VERSION_MINOR,2);
    glfwWindowHint(GLFW_OPENGL_PROFILE,GLFW_OPENGL_CORE_PROFILE);
    glfwWindowHint(GLFW_VISIBLE,GLFW_FALSE);
    glfwWindowHint(GLFW_DEPTH_BITS,24);
    glfwWindowHint(GLFW_STENCIL_BITS,8);
    glfwWindowHint(GLFW_DOUBLEBUFFER,GLFW_FALSE);
    GLFWwindow *w=glfwCreateWindow(128,96,"Xyo GL check",NULL,NULL);
    if(!w){
        glfwGetError(NULL);
        setenv("XYO_OSMESA_DEFAULT","1",1);
        glfwDefaultWindowHints();
        glfwWindowHint(GLFW_VISIBLE,GLFW_FALSE);
        w=glfwCreateWindow(128,96,"Xyo device capabilities",NULL,NULL);
    }
    if(!w){
        const char *reason=NULL;
        int e=glfwGetError(&reason);
        snprintf(report,sizeof report,"[XYO-G403] GLFW %d - %s",e,reason?reason:"cannot create GL 3.2");
    }else{
        glfwMakeContextCurrent(w);
        const unsigned char *(*getString)(unsigned int)=(void *)glfwGetProcAddress("glGetString");
        const unsigned char *version=getString?getString(0x1F02):NULL;
        const unsigned char *renderer=getString?getString(0x1F01):NULL;
        int major=glfwGetWindowAttrib(w,GLFW_CONTEXT_VERSION_MAJOR);
        int minor=glfwGetWindowAttrib(w,GLFW_CONTEXT_VERSION_MINOR);
        if(version && renderer && (major<3 || (major==3 && minor<2)))
            snprintf(report,sizeof report,"[XYO-G406] OpenGL 3.2 required, got %s / %s",version,renderer);
        else if(version && renderer){
            const char *driver=getenv("GALLIUM_DRIVER");
            BOOL software=driver && !strcmp(driver,"softpipe");
            const char *issue=strstr((const char *)renderer,software?"softpipe":"zink")?CheckShader():
                "[XYO-G411] Không mở được bộ dựng hình đã chọn. Hãy đổi trong cài đặt Xyo.";
            if(issue)snprintf(report,sizeof report,"%s",issue);
            else snprintf(report,sizeof report,"[Xyo] GL %s / %s (GLSL 150 draw and RGB readback passed)",version,renderer);
        }
        else snprintf(report,sizeof report,"[XYO-G404] GL context unavailable");
        glfwMakeContextCurrent(NULL);
        glfwDestroyWindow(w);
    }
    glfwDefaultWindowHints();
    atomic_store(&probing,false);
    return report;
}
static UIWindow *GameWindow(void){
    for(UIScene *scene in UIApplication.sharedApplication.connectedScenes){
        if([scene isKindOfClass:UIWindowScene.class] && scene.activationState==UISceneActivationStateForegroundActive)
            return ((UIWindowScene *)scene).keyWindow;
    }
    return nil;
}
void XyoReleaseBuffer(void *window){
    if(window!=atomic_load(&activeWindow))return;
    atomic_store(&activeWindow,NULL);
    atomic_store(&pointerLocked,false);
    dispatch_async(dispatch_get_main_queue(),^{[surface removeFromSuperview];surface=nil;});
}
// Only record the demo's own framebuffer during an explicitly requested UI test.
static void RecordFrame(CGImageRef image){
    static CFTimeInterval next=0;
    static NSInteger frames=0;
    static CFTimeInterval start=0;
    const char *testSession=getenv("XYO_TEST_FRAME");
    if(!testSession)return;
    CFTimeInterval now=CACurrentMediaTime();
    if(!start)start=now;
    frames++;
    if(now<next || now-start>1200)return;
    next=now+5;
    NSURL *docs=[NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *folder=[docs URLByAppendingPathComponent:@"XyoUITest" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    BOOL measure=getenv("XYO_MEASURE_RENDER")!=NULL;
    NSURL *capture=[folder URLByAppendingPathComponent:@"capture-once"];
    BOOL requested=!measure || [NSFileManager.defaultManager removeItemAtURL:capture error:nil];
    if(requested && [NSProcessInfo.processInfo.arguments containsObject:@"-XyoReviewPad"]){
        NSURL *requestFile=[folder URLByAppendingPathComponent:@"review-pad.txt"];
        NSString *req=[NSString stringWithContentsOfURL:requestFile encoding:NSUTF8StringEncoding error:nil];
        if(req.length && [NSFileManager.defaultManager removeItemAtURL:requestFile error:nil]){
            NSString *prefix=[NSString stringWithFormat:@"%d ",getpid()];
            if([req isEqual:[prefix stringByAppendingString:@"menu"]])[surface.overlay showMenu];
            if([req isEqual:[prefix stringByAppendingString:@"edit"]])[surface.overlay editLayout];
            if([req isEqual:[prefix stringByAppendingString:@"close"]])[surface.overlay closeMenu];
        }
        [surface layoutIfNeeded];
        UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:surface.bounds.size];
        NSData *ui=[renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *context){
            [surface drawViewHierarchyInRect:surface.bounds afterScreenUpdates:YES];
        }];
        [ui writeToURL:[folder URLByAppendingPathComponent:@"game-ui.png"] atomically:YES];
    }
    // Device integration test only. Accept only named actions for this exact
    // demo session, never a command or arbitrary coordinates.
    if(strcmp(testSession,"demo")==0 && [NSProcessInfo.processInfo.arguments containsObject:@"-XyoTestButtons"] &&
       ((CGImageGetWidth(image)==960 && CGImageGetHeight(image)==444) || (CGImageGetWidth(image)==720 && CGImageGetHeight(image)==334))){
        NSURL *tap=[folder URLByAppendingPathComponent:@"demo-action.txt"];
        NSString *request=[NSString stringWithContentsOfURL:tap encoding:NSUTF8StringEncoding error:nil];
        if(request.length && [NSFileManager.defaultManager removeItemAtURL:tap error:nil]){
            NSString *prefix=[NSString stringWithFormat:@"%d ",getpid()];
            int w=(int)CGImageGetWidth(image),h=(int)CGImageGetHeight(image);
            int y=[request isEqual:[prefix stringByAppendingString:@"continue"]]?h-16:
                  [request isEqual:[prefix stringByAppendingString:@"play"]]?h/4+58:0;
            int x=w/2;
            if([request isEqual:[prefix stringByAppendingString:@"enter-demo"]]){
                x=w/2+60;y=h/2+54;
            }
            if([request isEqual:[prefix stringByAppendingString:@"esc"]])SendTap(256);
            if([request isEqual:[prefix stringByAppendingString:@"save-to-title"]])y=h/4+114;
            if(y && !surface.inGame){
                Push((Event){x,y,0,0,1});
                Push((Event){x,y,0,0,0});
            }
        }
    }
    if(!requested)return;
    UIImage *frame=[UIImage imageWithCGImage:image scale:1 orientation:UIImageOrientationDownMirrored];
    UIGraphicsImageRendererFormat *format=[UIGraphicsImageRendererFormat defaultFormat];
    format.scale=1;format.opaque=YES;
    UIGraphicsImageRenderer *painter=[[UIGraphicsImageRenderer alloc] initWithSize:frame.size format:format];
    NSData *png=[painter PNGDataWithActions:^(UIGraphicsImageRendererContext *context){
        [frame drawAtPoint:CGPointZero];
    }];
    [png writeToURL:[folder URLByAppendingPathComponent:@"demo.png"] atomically:YES];
    [[NSString stringWithFormat:@"%.2f %ld",now-start,(long)frames] writeToURL:[folder URLByAppendingPathComponent:@"frames.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
// Test-only timing samples. Count distinct render submissions and cumulative
// time inside the driver's completion call, without compression in the loop.
static double lastStart,finishTime,renderCPU;
static unsigned swaps;
static void MeasureFrame(double finishDuration){
    if(!getenv("XYO_MEASURE_RENDER"))return;
    double now=CACurrentMediaTime();
    if(!lastStart){
        lastStart=now;renderCPU=clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)*1e-9;
        return;
    }
    finishTime+=finishDuration;swaps++;
    double elapsed=now-lastStart;
    if(elapsed<5)return;
    double thread=clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)*1e-9;
    @autoreleasepool {
        NSString *measurement=[NSString stringWithFormat:@"%.0f %.2f %.1f %.1f\n",NSDate.date.timeIntervalSince1970,swaps/elapsed,100*(thread-renderCPU)/elapsed,finishTime*1000/swaps];
        static NSInteger lastThermal=-1;
        NSInteger thermal=NSProcessInfo.processInfo.thermalState;
        if(thermal!=lastThermal){
            int logfd=open("logs/xyo-thermal.txt",O_WRONLY|O_CREAT|O_APPEND|O_NOFOLLOW,0600);
            if(logfd>=0){
                dprintf(logfd,"%.0f %ld\n",NSDate.date.timeIntervalSince1970,(long)thermal);
                close(logfd);lastThermal=thermal;
            }
        }
        int fd=open("logs/xyo-render.txt",O_WRONLY|O_CREAT|O_APPEND|O_NOFOLLOW,0600);
        if(fd>=0){write(fd,measurement.UTF8String,strlen(measurement.UTF8String));close(fd);}
    }
    lastStart=now;renderCPU=thread;finishTime=0;swaps=0;
}
void XyoPresentBuffer(void *window,const void *pixels,int width,int height,double finishDuration){
    MeasureFrame(finishDuration);
    if(atomic_load(&probing) || !pixels || width<2 || height<2 || width>4096 || height>4096 || atomic_exchange(&busy,true))return;
    @autoreleasepool {
        void *old=atomic_load(&activeWindow);
        if(old && old!=window){atomic_store(&busy,false);return;}
        atomic_store(&activeWindow,window);
        CFDataRef data=CFDataCreate(NULL,pixels,(CFIndex)width*height*4);
        CGDataProviderRef provider=CGDataProviderCreateWithCFData(data);
        CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
        CGImageRef image=CGImageCreate(width,height,8,32,width*4,space,
            kCGImageAlphaNoneSkipLast|kCGBitmapByteOrder32Big,provider,NULL,false,kCGRenderingIntentDefault);
        CGDataProviderRelease(provider);CGColorSpaceRelease(space);CFRelease(data);
        dispatch_async(dispatch_get_main_queue(),^{
            UIView *host=GameWindow().rootViewController.view;
            if(image && host && atomic_load(&activeWindow)==window){
                if(!surface){
                    surface=[[XyoGameSurface alloc] initWithFrame:host.bounds];
                    [host addSubview:surface];
                }
                [CATransaction begin];[CATransaction setDisableActions:YES];
                if(!CGSizeEqualToSize(surface.resolution,CGSizeMake(width,height))){
                    surface.resolution=CGSizeMake(width,height);[surface setNeedsLayout];[surface layoutIfNeeded];
                }
                [surface syncInputMode];
                surface.picture.contents=(__bridge id)image;
                [CATransaction commit];
                [surface.overlay presented];
                RecordFrame(image);
            }
            if(image)CGImageRelease(image);
            atomic_store(&busy,false);
        });
    }
}
