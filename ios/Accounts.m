#import "Workspace.h"
#import <Security/Security.h>
#import <WebKit/WebKit.h>

static NSString *const Client=@"00000000402b5328";
static NSString *const Redirect=@"https://login.live.com/oauth20_desktop.srf";
static NSString *const Scope=@"XboxLive.signin offline_access";
typedef void (^Response)(NSDictionary *,NSInteger,NSString *);

static NSString *Form(NSDictionary *items) {
    NSCharacterSet *safe=[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-._~"];
    NSMutableArray *pairs=[NSMutableArray array];
    for(NSString *key in items){[pairs addObject:[NSString stringWithFormat:@"%@=%@",key,[items[key] stringByAddingPercentEncodingWithAllowedCharacters:safe]]];}
    return [pairs componentsJoinedByString:@"&"];
}
static void Request(NSString *url,id body,NSString *bearer,Response done) {
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    r.timeoutInterval=30;r.cachePolicy=NSURLRequestReloadIgnoringLocalCacheData;
    [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if(body){r.HTTPMethod=@"POST";BOOL form=[body isKindOfClass:NSString.class];
        r.HTTPBody=form?[body dataUsingEncoding:NSUTF8StringEncoding]:[NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
        [r setValue:form?@"application/x-www-form-urlencoded":@"application/json" forHTTPHeaderField:@"Content-Type"];
    }
    if(bearer) [r setValue:[@"Bearer " stringByAppendingString:bearer] forHTTPHeaderField:@"Authorization"];
    NSURLSession *session=[NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    [[session dataTaskWithRequest:r completionHandler:^(NSData *data,NSURLResponse *response,NSError *err){
        NSInteger status=[(NSHTTPURLResponse *)response statusCode];
        id json=data.length?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
        NSDictionary *obj=[json isKindOfClass:NSDictionary.class]?json:@{};
        NSString *error=err.localizedDescription;
        if(!error && (status<200 || status>=300)) error=[NSString stringWithFormat:@"HTTP %ld",(long)status];
        dispatch_async(dispatch_get_main_queue(),^{done(obj,status,error);});
        [session finishTasksAndInvalidate];
    }] resume];
}
static NSString *ProfileID(NSString *raw) {
    NSString *s=[XyoText(raw) stringByReplacingOccurrencesOfString:@"-" withString:@""];
    if(s.length!=32 || [s rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"].invertedSet].location!=NSNotFound)return nil;
    return [[NSString stringWithFormat:@"%@-%@-%@-%@-%@",[s substringToIndex:8],[s substringWithRange:NSMakeRange(8,4)],[s substringWithRange:NSMakeRange(12,4)],[s substringWithRange:NSMakeRange(16,4)],[s substringFromIndex:20]] lowercaseString];
}
BOOL XyoSaveSession(NSString *accountID,NSDictionary *secrets) {
    NSData *data=[NSJSONSerialization dataWithJSONObject:secrets options:0 error:nil]; if(!data)return NO;
    NSDictionary *key=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:@"studio.xyo.launcher.sessions",(__bridge id)kSecAttrAccount:accountID};
    NSDictionary *values=@{(__bridge id)kSecValueData:data,(__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly};
    OSStatus status=SecItemUpdate((__bridge CFDictionaryRef)key,(__bridge CFDictionaryRef)values);
    if(status==errSecItemNotFound){NSMutableDictionary *item=key.mutableCopy;[item addEntriesFromDictionary:values];status=SecItemAdd((__bridge CFDictionaryRef)item,NULL);}
    return status==errSecSuccess;
}
void XyoLoginEly(NSString *username,NSString *password,XyoAuthResult result) {
    NSString *client=NSUUID.UUID.UUIDString;
    Request(@"https://authserver.ely.by/auth/authenticate",@{@"username":username,@"password":password,@"clientToken":client,@"requestUser":@YES},nil,^(NSDictionary *d,NSInteger status,NSString *err){
        NSDictionary *p=[d[@"selectedProfile"] isKindOfClass:NSDictionary.class]?d[@"selectedProfile"]:@{};
        NSString *uuid=ProfileID(p[@"id"]), *name=XyoText(p[@"name"]), *access=XyoText(d[@"accessToken"]);
        if(err || !uuid || !name.length || !access.length){result(nil,nil,XyoText(d[@"errorMessage"]).length?d[@"errorMessage"]:(err?:@"Ely.by chưa trả về hồ sơ người chơi."));return;}
        result(@{@"type":@"elyby",@"uuid":uuid,@"name":name},@{@"accessToken":access,@"clientToken":XyoText(d[@"clientToken"]).length?d[@"clientToken"]:client},nil);
    });
}

@interface MicrosoftLogin : UIViewController <WKNavigationDelegate>
@property(nonatomic,copy) XyoAuthResult done;
@property(nonatomic) BOOL refreshing;
@end
@implementation MicrosoftLogin {
    WKWebView *_browser; NSString *_state; BOOL _exchanging;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=@"Microsoft Account"; self.view.backgroundColor=UIColor.systemBackgroundColor;
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Hủy" style:UIBarButtonItemStylePlain target:self action:@selector(cancel)];
    WKWebViewConfiguration *cfg=[WKWebViewConfiguration new]; cfg.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
    _browser=[[WKWebView alloc] initWithFrame:self.view.bounds configuration:cfg];
    _browser.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    _browser.navigationDelegate=self; [self.view addSubview:_browser]; _state=NSUUID.UUID.UUIDString;
    NSString *query=Form(@{@"client_id":Client,@"response_type":@"code",@"redirect_uri":Redirect,@"scope":Scope,@"state":_state,@"prompt":@"select_account"});
    [_browser loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:[@"https://login.live.com/oauth20_authorize.srf?" stringByAppendingString:query]]]];
}
- (void)cancel {
    XyoAuthResult cb=self.done;
    if(!cb)return;
    self.done=nil;[_browser stopLoading];
    cb(nil,nil,nil);
    [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)finish:(NSDictionary *)account secrets:(NSDictionary *)secrets error:(NSString *)message {
    XyoAuthResult cb=self.done; if(!cb)return; self.done=nil;
    if(self.refreshing){cb(account,secrets,message);return;}
    [self dismissViewControllerAnimated:YES completion:^{cb(account,secrets,message);}];
}
- (void)fail:(NSString *)stage error:(NSString *)message {
    [self finish:nil secrets:nil error:[NSString stringWithFormat:@"%@ · %@",stage,message?:@"Phản hồi chưa có thông tin cần thiết."]];
}
- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))policy {
    NSURL *u=a.request.URL;
    if([u.scheme.lowercaseString isEqual:@"https"] && [u.host.lowercaseString isEqual:@"login.live.com"] && [u.path isEqual:@"/oauth20_desktop.srf"] && (!u.port || u.port.intValue==443) && a.targetFrame.isMainFrame){
        policy(WKNavigationActionPolicyCancel); if(_exchanging)return; _exchanging=YES;
        NSMutableDictionary *q=[NSMutableDictionary dictionary];for(NSURLQueryItem *x in [NSURLComponents componentsWithURL:u resolvingAgainstBaseURL:NO].queryItems) if(x.value)q[x.name]=x.value;
        if(![q[@"state"] isEqual:_state] || !XyoText(q[@"code"]).length){[self fail:@"Đăng nhập Microsoft" error:XyoText(q[@"error"]).length?q[@"error"]:@"Kết quả xác thực không hợp lệ."];return;}
        [_browser removeFromSuperview]; UIActivityIndicatorView *spin=[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleLarge]; spin.center=CGPointMake(CGRectGetMidX(self.view.bounds),CGRectGetMidY(self.view.bounds));[self.view addSubview:spin];[spin startAnimating]; self.title=@"Đang xác thực hồ sơ Minecraft";
        [self exchange:q[@"code"]];return;
    }
    policy([u.scheme.lowercaseString isEqual:@"https"] || [u.scheme isEqual:@"about"] ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)n withError:(NSError *)e{
    if(!_exchanging && e.code!=NSURLErrorCancelled && e.code!=102)[self fail:@"Microsoft" error:e.localizedDescription];
}
- (void)exchange:(NSString *)code {
    Request(@"https://login.live.com/oauth20_token.srf",Form(@{@"client_id":Client,@"code":code,@"grant_type":@"authorization_code",@"redirect_uri":Redirect,@"scope":Scope}),nil,^(NSDictionary *d,NSInteger status,NSString *err){
        if(!self.done)return;
        NSString *access=XyoText(d[@"access_token"]),*refresh=XyoText(d[@"refresh_token"]);if(err || !access.length){[self fail:@"Microsoft" error:err];return;}
        [self xboxTicket:access refresh:refresh];
    });
}
- (void)renew:(NSString *)previous {
    self.refreshing=YES;
    Request(@"https://login.live.com/oauth20_token.srf",Form(@{@"client_id":Client,@"refresh_token":previous,@"grant_type":@"refresh_token",@"scope":Scope}),nil,^(NSDictionary *d,NSInteger status,NSString *err){
        NSString *access=XyoText(d[@"access_token"]),*refresh=XyoText(d[@"refresh_token"]);
        if(err || !access.length){[self fail:@"Microsoft" error:@"Phiên đã hết hạn. Hãy đăng nhập lại."];return;}
        [self xboxTicket:access refresh:refresh.length?refresh:previous];
    });
}
- (void)xboxTicket:(NSString *)access refresh:(NSString *)refresh {
        NSDictionary *body=@{@"Properties":@{@"AuthMethod":@"RPS",@"SiteName":@"user.auth.xboxlive.com",@"RpsTicket":[@"d=" stringByAppendingString:access]},@"RelyingParty":@"http://auth.xboxlive.com",@"TokenType":@"JWT"};
        Request(@"https://user.auth.xboxlive.com/user/authenticate",body,nil,^(NSDictionary *x,NSInteger xs,NSString *xe){
            if(!self.done)return;
            NSString *token=XyoText(x[@"Token"]);if(xe||!token.length){[self fail:@"Xbox Live" error:xe];return;}
            [self authorizeXbox:token refresh:refresh];
        });
}
- (void)authorizeXbox:(NSString *)xbox refresh:(NSString *)refresh {
    Request(@"https://xsts.auth.xboxlive.com/xsts/authorize",@{@"Properties":@{@"SandboxId":@"RETAIL",@"UserTokens":@[xbox]},@"RelyingParty":@"rp://api.minecraftservices.com/",@"TokenType":@"JWT"},nil,^(NSDictionary *d,NSInteger status,NSString *err){
        if(!self.done)return;
        NSString *token=XyoText(d[@"Token"]);NSDictionary *claims=[d[@"DisplayClaims"] isKindOfClass:NSDictionary.class]?d[@"DisplayClaims"]:@{};
        NSArray *xui=[claims[@"xui"] isKindOfClass:NSArray.class]?claims[@"xui"]:@[]; NSDictionary *claim=[xui.firstObject isKindOfClass:NSDictionary.class]?xui.firstObject:@{};
        NSString *hash=XyoText(claim[@"uhs"]);if(err||!token.length||!hash.length){[self fail:@"XSTS" error:d[@"XErr"]?[NSString stringWithFormat:@"Xbox trả mã %@",d[@"XErr"]]:err];return;}
        Request(@"https://api.minecraftservices.com/authentication/login_with_xbox",@{@"identityToken":[NSString stringWithFormat:@"XBL3.0 x=%@;%@",hash,token]},nil,^(NSDictionary *mc,NSInteger ms,NSString *me){
            if(!self.done)return;
            NSString *access=XyoText(mc[@"access_token"]);if(me||!access.length){[self fail:@"Minecraft Services" error:me];return;}
            Request(@"https://api.minecraftservices.com/minecraft/profile",nil,access,^(NSDictionary *p,NSInteger ps,NSString *pe){
                if(!self.done)return;
                NSString *uuid=ProfileID(p[@"id"]),*name=XyoText(p[@"name"]);
                if(pe || !uuid || !name.length){[self fail:@"Hồ sơ Minecraft" error:ps==404?@"Tài khoản chưa có hồ sơ Minecraft Java.":pe];return;}
                [self finish:@{@"type":@"microsoft",@"uuid":uuid,@"name":name} secrets:@{@"accessToken":access,@"refreshToken":refresh,@"expiresAt":@([NSDate date].timeIntervalSince1970+[mc[@"expires_in"] doubleValue])} error:nil];
            });
        });
    });
}
@end
void XyoLoginMicrosoft(UIViewController *host,XyoAuthResult result){
    MicrosoftLogin *v=[MicrosoftLogin new];v.done=result;
    __weak MicrosoftLogin *login=v;
    XyoPresentNavigationCard(host,v,650,^{[login cancel];});
}


// All network calls here use Minecraft Services and the account already chosen
// in Xyo. A network or authentication error must never silently change accounts.
void XyoVerifyJavaLicense(NSDictionary *account,NSDictionary *session,BOOL allowRefresh,void (^done)(NSDictionary *,NSString *)){
    NSString *access=XyoText(session[@"accessToken"]),*refresh=XyoText(session[@"refreshToken"]);
    if(!access.length || [session[@"expiresAt"] doubleValue]<=NSDate.date.timeIntervalSince1970+90){
        if(!allowRefresh || !refresh.length){done(nil,@"[XYO-A401] Đăng nhập lại tài khoản Microsoft để chơi.");return;}
        MicrosoftLogin *renewal=[MicrosoftLogin new];
        renewal.done=^(NSDictionary *profile,NSDictionary *newSession,NSString *error){
            if(error || ![account[@"uuid"] isEqual:profile[@"uuid"]]){
                done(nil,@"[XYO-A401] Không thể gia hạn. Đăng nhập lại tài khoản Microsoft.");return;
            }
            if(!XyoSaveSession(account[@"key"],newSession)){
                done(nil,@"[XYO-A402] Không lưu được phiên mới vào Keychain.");return;
            }
            XyoVerifyJavaLicense(account,newSession,NO,done);
        };
        [renewal renew:refresh];return;
    }
    Request(@"https://api.minecraftservices.com/entitlements/mcstore",nil,access,^(NSDictionary *response,NSInteger status,NSString *err){
        if(status==401 && allowRefresh && refresh.length){
            XyoVerifyJavaLicense(account,@{@"refreshToken":refresh},YES,done);return;
        }
        if(err || ![response[@"items"] isKindOfClass:NSArray.class]){
            done(nil,status==401?@"[XYO-A401] Đăng nhập lại tài khoản Microsoft.":@"[XYO-A403] Không xác minh được quyền chơi Java. Kiểm tra kết nối.");return;
        }
        BOOL entitled=NO;
        for(id item in response[@"items"])if([item isKindOfClass:NSDictionary.class] &&
            ([item[@"name"] isEqual:@"game_minecraft"] || [item[@"name"] isEqual:@"product_minecraft"])){entitled=YES;break;}
        if(!entitled){done(nil,@"[XYO-A404] Tài khoản này chưa có quyền chơi Java. Đổi tài khoản hoặc đăng xuất để chơi demo.");return;}
        Request(@"https://api.minecraftservices.com/minecraft/profile",nil,access,^(NSDictionary *p,NSInteger ps,NSString *pe){
            NSString *uuid=ProfileID(p[@"id"]),*name=XyoText(p[@"name"]);
            if(pe || ![uuid isEqual:account[@"uuid"]] || !name.length){
                done(nil,@"[XYO-A405] Không xác nhận được hồ sơ Minecraft Java đã chọn.");return;
            }
            if(![[NSUserDefaults.standardUserDefaults stringForKey:@"activePlayer"] isEqual:account[@"key"]]){
                done(nil,@"[XYO-A406] Tài khoản đã đổi. Nhấn Chơi để dùng tài khoản mới.");return;
            }
            NSMutableDictionary *resolved=account.mutableCopy;resolved[@"name"]=name;
            done(resolved,nil);
        });
    });
}

XyoPlayMode XyoAccountMode(NSDictionary *account) {
    if(!account)return XyoResolvePlayMode(XyoIdentityGuest);
    NSString *kind=XyoText(account[@"type"]),*name=XyoText(account[@"name"]);
    NSString *uuid=ProfileID(account[@"uuid"]);
    if(!uuid || !name.length)return XyoPlayUnavailable;
    if([kind isEqual:@"guest"] && !account[@"key"])return XyoResolvePlayMode(XyoIdentityGuest);
    if(![account[@"key"] isEqual:[NSString stringWithFormat:@"%@/%@",kind,uuid]])return XyoPlayUnavailable;
    XyoIdentity provider=[kind isEqual:@"offline"]?XyoIdentityOffline:
        [kind isEqual:@"microsoft"]?XyoIdentityMicrosoft:
        [kind isEqual:@"elyby"]?XyoIdentityEly:XyoIdentityUnknown;
    return XyoResolvePlayMode(provider);
}
