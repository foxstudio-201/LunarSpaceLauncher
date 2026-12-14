#import <UIKit/UIKit.h>

@interface XyoGameKey : UIButton
@property(nonatomic) int inputCode;
@property(nonatomic) BOOL keyIsDown;
- (instancetype)initWithTitle:(NSString *)title code:(int)code;
@end

@interface XyoGameOverlay : UIView
- (instancetype)initWithKeys:(NSArray<XyoGameKey *> *)keys slots:(UIView *)slots;
- (void)updateWithFrames:(const CGRect *)frames count:(NSUInteger)count slots:(CGRect)slots locked:(BOOL)locked;
- (void)pointTo:(CGPoint)point;
- (void)presented;
- (void)releaseInputs;
- (void)closeMenu;
- (void)showMenu;
- (void)editLayout;
@property(nonatomic,readonly) BOOL blocking;
@property(nonatomic,copy) void (^editorDidFinish)(void);
@property(nonatomic,copy) void (^resetKeys)(void);
@end
