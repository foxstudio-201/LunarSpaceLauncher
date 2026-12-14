#import "XyoUI.h"

#import "java/PlayMode.h"
XyoPlayMode XyoAccountMode(NSDictionary *account);

extern char *xyo_catalog(const char *, const char *);
extern char *xyo_offline_uuid(const char *);
extern void xyo_free_string(char *);
UIImage *XyoArtwork(NSString *name, CGFloat points, UITraitCollection *traits);
typedef void (^XyoAction)(void);
typedef void (^XyoAuthResult)(NSDictionary *account, NSDictionary *secrets, NSString *error);
void XyoLoginMicrosoft(UIViewController *host, XyoAuthResult result);
void XyoLoginEly(NSString *username, NSString *password, XyoAuthResult result);
void XyoPresentNavigationCard(UIViewController *host, UIViewController *root, CGFloat width, XyoAction cancel);
BOOL XyoSaveSession(NSString *accountID, NSDictionary *secrets);

typedef struct {
    NSUInteger done, count;
    long long bytes, total;
} XyoTransferMetrics;

@interface XyoWorkspace : NSObject
@property(nonatomic,copy) void (^transfer)(NSString *title,NSString *detail,double fraction,XyoTransferMetrics metrics,XyoAction pause);
- (void)prepareSelection:(NSDictionary *)instance;
@property(nonatomic, weak) UIViewController *host;
@property(nonatomic, copy) XyoAction refresh;
@property(nonatomic, copy) void (^navigate)(uint32_t);
@property(nonatomic, strong) NSDictionary *selectedInstance;
- (void)populate:(NSInteger)page stack:(UIStackView *)stack;
- (NSArray<NSDictionary *> *)allInstances;
- (NSDictionary *)homeInstance;
- (NSString *)playTitle;
- (NSString *)playProfileLabel;
- (NSDictionary *)account;
- (NSString *)providerName:(NSString *)kind;
- (void)logoutActiveAccount;
- (void)showHelp;
- (void)play:(NSDictionary *)instance;
- (void)newInstance;
- (void)configureVersion:(NSString *)version;
- (BOOL)recordSuccessfulPlay:(NSString *)instanceID;
@end

NSString *XyoText(id object);
NSString *XyoGroup(NSString *key);
UIButton *XyoButton(NSString *title, NSString *detail, UIImage *image, XyoAction action);
UILabel *XyoLabel(NSString *text, BOOL heading);
void XyoMessage(UIViewController *host, NSString *title, NSString *text);
void XyoPresentCatalog(UIViewController *host, void (^picked)(NSString *));
