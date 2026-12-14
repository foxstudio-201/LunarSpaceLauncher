#import "../Workspace.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <dlfcn.h>
#include <math.h>

static NSUserDefaults *InputSettings(void){return NSUserDefaults.standardUserDefaults;}
static NSString *CleanLayoutTitle(id v){
    if(![v isKindOfClass:NSString.class])return nil;
    NSString *s=[v stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return s.length && s.length<=48 && [s rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location==NSNotFound?s:nil;
}
static BOOL ValueIn(id v,double lo,double hi){
    return [v isKindOfClass:NSNumber.class] && isfinite([v doubleValue]) && [v doubleValue]>=lo && [v doubleValue]<=hi;
}
static BOOL ValidBindings(id bindings){
    if(![bindings isKindOfClass:NSDictionary.class] || [bindings count]>25)return NO;
    NSSet *allowed=[NSSet setWithArray:@[@"title",@"scale",@"x",@"y",@"code"]];
    for(NSString *index in bindings){
        id row=bindings[index];
        if([index isEqual:@"count"]){
            if(!ValueIn(row,0,8) || floor([row doubleValue])!=[row doubleValue])return NO;
            continue;
        }
        if(![index isEqual:@(index.integerValue).stringValue] || index.integerValue<0 || index.integerValue>23 ||
           ![row isKindOfClass:NSDictionary.class])return NO;
        for(NSString *field in row)if(![allowed containsObject:field])return NO;
        for(NSString *axis in @[@"x",@"y"])if(row[axis] && !ValueIn(row[axis],0,1))return NO;
        if(row[@"scale"] && !ValueIn(row[@"scale"],.75,1.61))return NO;
        if(row[@"code"] || row[@"title"]){
            id code=row[@"code"];NSString *label=CleanLayoutTitle(row[@"title"]);
            if(index.integerValue>=22 || !label || label.length>12 || !ValueIn(code,-2,348) ||
               [code intValue]!=[code doubleValue] || ([code intValue]>-1 && [code intValue]<32))return NO;
        }
    }
    return YES;
}
static NSDictionary *Pack(NSString *name,NSDictionary *keys,BOOL analog,BOOL left){
    return @{@"schema":@"xyo.controls.v1",@"name":name,@"buttons":keys,
             @"analog":@(analog),@"leftHand":@(left)};
}
static NSDictionary *Capture(NSString *name){
    return Pack(name,[InputSettings() dictionaryForKey:@"gameControls.v1"]?:@{},
        [InputSettings() boolForKey:@"gameAnalog"],[InputSettings() boolForKey:@"leftHand"]);
}
static NSDictionary *Parse(NSURL *url){
    NSNumber *size=nil,*regular=nil;
    [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
    [url getResourceValue:&regular forKey:NSURLIsRegularFileKey error:nil];
    if(!regular.boolValue || !size || size.unsignedLongLongValue>65536)return nil;
    NSData *bytes=[NSData dataWithContentsOfURL:url];
    if(!bytes.length || bytes.length>65536)return nil;
    id data=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:nil];
    if(![data isKindOfClass:NSDictionary.class] || ![data[@"schema"] isEqual:@"xyo.controls.v1"] ||
       !CleanLayoutTitle(data[@"name"]) || !ValidBindings(data[@"buttons"]) ||
       !ValueIn(data[@"analog"],0,1) || !ValueIn(data[@"leftHand"],0,1))return nil;
    return Pack(CleanLayoutTitle(data[@"name"]),data[@"buttons"],[data[@"analog"] boolValue],[data[@"leftHand"] boolValue]);
}

@interface XyoLayouts : UITableViewController <UIDocumentPickerDelegate>
@property(nonatomic,strong) NSMutableArray<NSDictionary *> *items;
@property(nonatomic) NSUInteger selected;
@property(nonatomic,strong) NSURL *exportFile;
@end

@implementation XyoLayouts
- (void)viewDidLoad{
    [super viewDidLoad];self.title=@"Bố cục điều khiển";
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Đóng" style:UIBarButtonItemStyleDone target:self action:@selector(close)];
    self.items=[[InputSettings() arrayForKey:@"layouts.v1"] mutableCopy]?:[NSMutableArray array];
    if(!self.items.count){
        BOOL analog=[InputSettings() boolForKey:@"gameAnalog"];
        [self.items addObject:Capture(@"Bố cục 1")];
        [self.items addObject:Pack(analog?@"Mũi tên":@"Cần analog",@{},!analog,NO)];
    }
    self.selected=MIN(self.items.count-1,(NSUInteger)[InputSettings() integerForKey:@"currentLayout"]);
    self.tableView.sectionHeaderHeight=32;self.tableView.sectionFooterHeight=6;
    self.tableView.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentAutomatic;
    [self snapshot];
    if([NSProcessInfo.processInfo.arguments containsObject:@"-XyoLayoutReview"]){
        __weak XyoLayouts *weak=self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
            if(!weak.view.window || weak.presentedViewController)return;
            [weak verifyFiles];[weak capture:@"layout-list"];[weak edit];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,NSEC_PER_SEC),dispatch_get_main_queue(),^{
                if([NSStringFromClass(weak.view.window.rootViewController.presentedViewController.presentedViewController.class) isEqual:@"XyoLayoutEditor"] ||
                   [NSStringFromClass(weak.presentedViewController.class) isEqual:@"XyoLayoutEditor"]){
                    [weak capture:@"layout-editor"];
                }
            });
        });
    }
}
- (NSURL *)reviewDirectory{
    NSFileManager *fm=NSFileManager.defaultManager;
    NSURL *docs=[fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *base=[docs URLByAppendingPathComponent:@"XyoUITest" isDirectory:YES];
    [fm createDirectoryAtURL:base withIntermediateDirectories:YES attributes:nil error:nil];return base;
}
- (void)capture:(NSString *)name{
    UIViewController *page=self.presentedViewController?:self;
    UIView *view=page==self?(self.navigationController.view?:self.view):page.view;
    if(!view.window || view.window.windowScene.activationState!=UISceneActivationStateForegroundActive)return;
    if(page!=self && ![NSStringFromClass(page.class) isEqual:@"XyoLayoutEditor"])return;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc] initWithSize:view.bounds.size];
    NSData *data=[renderer PNGDataWithActions:^(UIGraphicsImageRendererContext *ctx){
        [view drawViewHierarchyInRect:(CGRect){CGPointZero,view.bounds.size} afterScreenUpdates:YES];
    }];
    [data writeToURL:[[self reviewDirectory] URLByAppendingPathComponent:[name stringByAppendingString:@".png"]] atomically:YES];
}
- (void)verifyFiles{
    NSDictionary *spec=Pack(@"Analog + F5",@{@"count":@1,@"14":@{@"code":@294,@"title":@"F5",@"x":@0.78,@"y":@0.46,@"scale":@1.1}},YES,NO);
    NSURL *file=[[self reviewDirectory] URLByAppendingPathComponent:@"sample-layout.json"];
    NSData *data=[NSJSONSerialization dataWithJSONObject:spec options:NSJSONWritingPrettyPrinted error:nil];
    BOOL ok=[data writeToURL:file atomically:YES] && [Parse(file) isEqual:spec] &&
        !ValidBindings(@{@"count":@9}) && !ValidBindings(@{@"2":@{@"x":@-1}}) &&
        !ValidBindings(@{@"24":@{}}) && !ValidBindings(@{@"1":@{@"code":@999,@"title":@"W"}}) &&
        !ValidBindings(@{@"1":@{@"action":@"unknown"}}) && !ValidBindings(@{@"1":@{@"scale":@100}});
    [(ok?@"OK":@"FAIL") writeToURL:[[self reviewDirectory] URLByAppendingPathComponent:@"layout-test.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
- (void)close{[self dismissViewControllerAnimated:YES completion:nil];}
- (void)persist{
    [InputSettings() setObject:self.items forKey:@"layouts.v1"];
    [InputSettings() setInteger:self.selected forKey:@"currentLayout"];[self.tableView reloadData];
}
- (void)snapshot{
    self.items[self.selected]=Capture(self.items[self.selected][@"name"]);[self persist];
}
- (void)choose:(NSUInteger)i{
    if(i>=self.items.count)return;
    [self snapshot];self.selected=i;
    NSDictionary *selected=self.items[i];
    [InputSettings() setObject:selected[@"buttons"] forKey:@"gameControls.v1"];
    [InputSettings() setBool:[selected[@"analog"] boolValue] forKey:@"gameAnalog"];
    [InputSettings() setBool:[selected[@"leftHand"] boolValue] forKey:@"leftHand"];
    [self persist];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{return 3;}
- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section{return section==0?self.items.count:section==1?4:3;}
- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section{
    if(section==0)return @"Chọn bố cục để dùng trong game";
    if(section==1)return self.items[self.selected][@"name"];
    return @"Quản lý bố cục";
}
- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path{
    UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    if(path.section==0){
        NSDictionary *value=self.items[path.row];cell.textLabel.text=value[@"name"];
        cell.detailTextLabel.text=[value[@"analog"] boolValue]?@"Cần analog":@"Mũi tên";
        cell.accessoryType=self.selected==path.row?UITableViewCellAccessoryCheckmark:UITableViewCellAccessoryNone;
    }else{
        cell.textLabel.text=path.section==1?@[@"Sắp xếp và gán phím",@"Đổi tên",@"Xuất bố cục JSON",@"Xóa bố cục"][path.row]:
            @[@"Tạo bố cục mới",@"Nhân bản bố cục đang dùng",@"Nhập bố cục JSON"][path.row];
        if(path.section==1 && path.row==3)cell.textLabel.textColor=self.items.count>1?UIColor.systemRedColor:UIColor.secondaryLabelColor;
        else cell.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}
- (void)edit{
    NSString *path=[NSBundle.mainBundle.privateFrameworksPath stringByAppendingPathComponent:@"libglfw.dylib"];
    static void *library;
    if(!library)library=dlopen(path.fileSystemRepresentation,RTLD_NOW|RTLD_LOCAL);
    void (*openEditor)(UIViewController *,void (^)(void))=library?(void *)dlsym(library,"XyoEditControls"):NULL;
    if(!openEditor){XyoMessage(self,@"[XYO-C101]",@"Không nạp được trình chỉnh nút.");return;}
    __weak XyoLayouts *weak=self;
    openEditor(self,^{[weak snapshot];});
}
- (NSString *)uniqueName:(NSString *)name except:(NSInteger)except{
    NSMutableSet *taken=[NSMutableSet set];
    for(NSInteger i=0;i<(NSInteger)self.items.count;i++)if(i!=except)[taken addObject:[self.items[i][@"name"] lowercaseString]];
    NSString *test=name;
    for(int n=2;[taken containsObject:test.lowercaseString];n++){
        NSString *prefix=name.length<=40?name:[name substringWithRange:[name rangeOfComposedCharacterSequencesForRange:NSMakeRange(0,39)]];
        test=[NSString stringWithFormat:@"%@ (%d)",prefix,n];
    }
    return test;
}
- (void)nameLayout:(NSInteger)action{
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:action==0?@"Đổi tên":@"Tên bố cục" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f){
        f.text=action==0?self.items[self.selected][@"name"]:[NSString stringWithFormat:@"Bố cục %lu",(unsigned long)self.items.count+1];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weak=alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Lưu" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){
        NSString *name=CleanLayoutTitle(weak.textFields.firstObject.text);
        if(!name){XyoMessage(self,@"Tên chưa hợp lệ",@"Nhập tên từ 1 đến 48 ký tự.");return;}
        name=[self uniqueName:name except:action==0?(NSInteger)self.selected:-1];
        if(action==0){self.items[self.selected]=Capture(name);[self persist];}
        else{[self.items addObject:action==1?Pack(name,@{},NO,NO):Capture(name)];[self choose:self.items.count-1];}
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)removeSelected{
    if(self.items.count<2){XyoMessage(self,@"Giữ lại một bố cục",@"Hãy tạo hoặc nhập thêm một bố cục trước khi xóa.");return;}
    UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"Xóa bố cục?" message:self.items[self.selected][@"name"] preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Xóa" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){
        NSUInteger old=self.selected;[self choose:old?0:1];
        [self.items removeObjectAtIndex:old];self.selected=0;[self persist];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)openFile:(BOOL)exporting{
    UIDocumentPickerViewController *picker;
    if(exporting){
        [self snapshot];
        NSURL *folder=[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        self.exportFile=[folder URLByAppendingPathComponent:[NSString stringWithFormat:@"Xyo-controls-%@.json",[NSUUID.UUID.UUIDString substringToIndex:8]]];
        NSData *data=[NSJSONSerialization dataWithJSONObject:self.items[self.selected] options:NSJSONWritingPrettyPrinted|NSJSONWritingSortedKeys error:nil];
        if(![data writeToURL:self.exportFile atomically:YES] || !Parse(self.exportFile)){
            [self finishExport];XyoMessage(self,@"[XYO-C102]",@"Không xuất được bố cục này.");return;
        }
        picker=[[UIDocumentPickerViewController alloc] initForExportingURLs:@[self.exportFile] asCopy:YES];
    }else{
        picker=[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    }
    picker.delegate=self;[self presentViewController:picker animated:YES completion:nil];
}
- (void)finishExport{
    if(self.exportFile)[NSFileManager.defaultManager removeItemAtURL:self.exportFile error:nil];
    self.exportFile=nil;
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c{[self finishExport];}
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls{
    if(self.exportFile){[self finishExport];return;}
    NSDictionary *value=urls.count==1?Parse(urls.firstObject):nil;
    if(!value){XyoMessage(self,@"[XYO-C103]",@"Chọn JSON bố cục Xyo hợp lệ, tối đa 64 KB.");return;}
    NSMutableDictionary *entry=value.mutableCopy;entry[@"name"]=[self uniqueName:value[@"name"] except:-1];
    [self.items addObject:entry];[self persist];
    [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:self.items.count-1 inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
}
- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path{
    [table deselectRowAtIndexPath:path animated:YES];
    if(path.section==0)[self choose:path.row];
    else if(path.section==1){
        if(path.row==0)[self edit];
        if(path.row==1)[self nameLayout:0];
        if(path.row==2)[self openFile:YES];
        if(path.row==3)[self removeSelected];
    }else if(path.row==2)[self openFile:NO];
    else [self nameLayout:path.row+1];
}
@end

void XyoManageLayouts(UIViewController *host){
    XyoLayouts *layouts=[[XyoLayouts alloc] initWithStyle:UITableViewStyleInsetGrouped];
    XyoPresentNavigationCard(host,layouts,640,nil);
}
