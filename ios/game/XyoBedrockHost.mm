#import "XyoBedrockHost.h"

static NSError *GameError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"studio.xyo.bedrock" code:code
                           userInfo:@{NSLocalizedDescriptionKey:message}];
}

static void PutWorldValue(void *context, const char *name, const double *v, size_t count) {
    NSMutableDictionary *out=(__bridge NSMutableDictionary *)context;
    NSString *key=[NSString stringWithUTF8String:name];
    if (count==1) out[key]=@(v[0]);
    else out[key]=@[@(v[0]),@(v[1])];
}

@interface XyoBedrockHost ()
@property(atomic,copy,readwrite,nullable) NSString *selectedPackID;
@end

@implementation XyoBedrockHost {
    UIViewController *_game;
    id<MTLDevice> _device;
    XyoGameLauncher *_launcher;
    void (^_exit)(NSError *);
}

+ (instancetype)rootWithGame:(UIViewController *)game gameVersion:(NSString *)version
                      device:(id<MTLDevice>)device error:(NSError **)error {
    if (!NSThread.isMainThread || !game || game.parentViewController || game.viewIfLoaded.window) {
        if (error) *error=GameError(1,@"Cần tạo màn hình Xyo trước khi hiển thị game.");
        return nil;
    }
    XyoBedrockHost *root=[[self alloc] initWithNibName:nil bundle:nil];
    root->_game=game;
    root->_device=device;
    root->_launcher=[XyoGameLauncher installOnController:root gameVersion:version device:device error:error];
    return root->_launcher ? root : nil;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }
- (UIViewController *)childViewControllerForStatusBarHidden { return self.childViewControllers.lastObject; }
- (UIViewController *)childViewControllerForStatusBarStyle { return self.childViewControllers.lastObject; }

- (void)xyoLauncher:(XyoGameLauncher *)launcher playUntilExit:(void (^)(NSError *))exit {
    if (launcher!=_launcher || _exit || _game.parentViewController) {
        exit(GameError(2,@"Bedrock đã mở hoặc không thuộc phiên Xyo này."));
        return;
    }
    [launcher shaderStatus:^(NSDictionary *state) {
        if (![state[@"inGame"] boolValue] || state[@"error"]) {
            exit(GameError(3,@"Không đọc được trạng thái gói shader."));
            return;
        }
        id key=state[@"pendingId"];
        if (![key isKindOfClass:NSString.class]) key=state[@"activeId"];
        self.selectedPackID=[key isKindOfClass:NSString.class] ? key : nil;
        self->_exit=[exit copy];
        UIViewController *game=self->_game;
        [self addChildViewController:game];
        game.view.frame=self.view.bounds;
        game.view.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
        [self.view addSubview:game.view];
        [game didMoveToParentViewController:self];
        [self setNeedsStatusBarAppearanceUpdate];
        UIAccessibilityPostNotification(UIAccessibilityScreenChangedNotification,nil);
    }];
}

- (void)returnToLauncher:(NSError *)problem {
    NSAssert(NSThread.isMainThread,@"UIKit requires the main thread");
    if (!_exit) return;
    void (^complete)(NSError *)=_exit;
    _exit=nil;
    self.selectedPackID=nil;
    [_game willMoveToParentViewController:nil];
    [_game.view removeFromSuperview];
    [_game removeFromParentViewController];
    complete(problem);
}

- (BOOL)encodeState:(const XyoWorldState *)state
    cameraConstants:(NSData *)camera
        environment:(NSDictionary<NSString *,id> *)environment
           textures:(NSDictionary<NSString *,id<MTLTexture>> *)textures
            terrain:(NSArray<IRIBedrockMesh *> *)terrain
              water:(NSArray<IRIBedrockMesh *> *)water
                sky:(NSArray<IRIBedrockMesh *> *)sky
          celestial:(NSArray<IRIBedrockMesh *> *)celestial
      shadowTerrain:(NSArray<IRIBedrockMesh *> *)shadowTerrain
        shadowWater:(NSArray<IRIBedrockMesh *> *)shadowWater
           commands:(id<MTLCommandBuffer>)commands
           drawable:(id<CAMetalDrawable>)drawable
              error:(NSError **)error {
    if (error) *error=nil;
    if (!self.selectedPackID) return NO;
    NSMutableDictionary *values=[environment mutableCopy];
    if (!values || !textures || !terrain.count || !water || !sky || !celestial ||
        !shadowTerrain || !shadowWater ||
        !XyoWorldToShader(state,camera.bytes,camera.length,PutWorldValue,(__bridge void *)values)) {
        if (error) *error=GameError(4,@"Thiếu dữ liệu thế giới hoặc camera Bedrock không hợp lệ.");
        return NO;
    }
    NSDictionary *meshes=@{@"terrain":[terrain copy],@"water":[water copy],@"sky":[sky copy],
        @"celestial":[celestial copy],@"shadow_terrain":[shadowTerrain copy],@"shadow_water":[shadowWater copy]};
    IRIBedrockFrame *frame=[[IRIBedrockFrame alloc] initWithDevice:_device dimension:state->dimension
        opaqueVertexConstants:camera worldTicks:state->timeOfDayTicks frameNumber:state->frame
        deltaSeconds:state->deltaSeconds environment:values textures:textures meshes:meshes];
    if (!frame) {
        if (error) *error=GameError(5,@"Không tạo được khung hình cho chiều không gian này.");
        return NO;
    }
    return [_launcher encodeWorld:frame commands:commands drawable:drawable error:error];
}
@end

@implementation XyoChunkGeometry {
    IRIBedrockMesh *_geometry;
    XyoInstanceLayout _instances;
}

- (instancetype)initWithGeometry:(IRIBedrockMesh *)geometry {
    if ((self=[super init])) _geometry=geometry;
    return self;
}

+ (instancetype)prepareLayout:(MTLVertexDescriptor *)layout
                       buffers:(NSDictionary<NSNumber *,id<MTLBuffer>> *)buffers
                       offsets:(NSDictionary<NSNumber *,NSNumber *> *)offsets
                   vertexCount:(NSUInteger)vertexCount
                       indices:(id<MTLBuffer>)indices
                     indexType:(MTLIndexType)indexType
                   indexOffset:(NSUInteger)offset
                         faces:(const IRIClassicFace *)faces
                     faceCount:(NSUInteger)count error:(NSError **)error {
    id<MTLDevice> device=indices.device;
    NSUInteger width=indexType==MTLIndexTypeUInt16 ? 2 : 4;
    if (!device || !layout || !faces || !count || !vertexCount ||
        (indexType!=MTLIndexTypeUInt16 && indexType!=MTLIndexTypeUInt32) ||
        offset%width || offset>indices.length || count>(indices.length-offset)/width/6 ||
        (indexType==MTLIndexTypeUInt16 && vertexCount>65536)) {
        if (error) *error=GameError(6,@"Dữ liệu tam giác của khối không hợp lệ.");
        return nil;
    }
    MTLVertexDescriptor *perVertex=[layout copy];
    XyoInstanceLayout instances={};
    MTLVertexAttributeDescriptor *first=layout.attributes[4];
    if (first.format!=MTLVertexFormatInvalid) {
        NSUInteger slot=first.bufferIndex;
        MTLVertexBufferLayoutDescriptor *binding=slot<31 ? layout.layouts[slot] : nil;
        if (binding.stepFunction!=MTLVertexStepFunctionPerInstance || binding.stepRate!=1 ||
            binding.stride<12*sizeof(float)) {
            if (error) *error=GameError(8,@"Bố cục dữ liệu nhóm địa hình chưa được hỗ trợ.");
            return nil;
        }
        instances.stride=binding.stride;
        for (NSUInteger r=0;r<3;++r) {
            MTLVertexAttributeDescriptor *row=layout.attributes[4+r];
            if (row.format!=MTLVertexFormatFloat4 || row.bufferIndex!=slot ||
                row.offset>instances.stride-4*sizeof(float)) {
                if (error) *error=GameError(9,@"Thiếu hàng ma trận của nhóm địa hình.");
                return nil;
            }
            instances.rows[r]=row.offset;
            perVertex.attributes[4+r].format=MTLVertexFormatInvalid;
        }
    }
    if (!IRICopyClassicTerrainDescriptor12652(perVertex,error)) return nil;
    NSMutableDictionary *streams=[NSMutableDictionary dictionary];
    NSMutableDictionary *starts=[NSMutableDictionary dictionary];
    for (NSUInteger a=0;a<4;a++) {
        NSUInteger slot=layout.attributes[a].bufferIndex;
        NSUInteger stride=layout.layouts[slot].stride;
        id<MTLBuffer> buffer=buffers[@(slot)];
        NSUInteger start=[offsets[@(slot)] unsignedIntegerValue];
        if (!stride || buffer.device!=device || start>=buffer.length ||
            vertexCount>(buffer.length-start)/stride) {
            if (error) *error=GameError(7,@"Thiếu dữ liệu đỉnh trên thiết bị Metal của game.");
            return nil;
        }
        streams[@(slot)]=buffer;
        starts[@(slot)]=@(start);
    }
    IRIBedrockMesh *mesh=[IRIBedrockMesh new];
    mesh.layout=perVertex;
    mesh.vertices=[streams copy];
    mesh.offsets=[starts copy];
    mesh.indices=indices;
    mesh.indexType=indexType;
    mesh.indexOffset=offset;
    mesh.count=count*6;
    if (![mesh prepareFaces:faces count:count vertexCount:vertexCount device:device error:error]) return nil;
    XyoChunkGeometry *prepared=[[self alloc] initWithGeometry:mesh];
    if (prepared) prepared->_instances=instances;
    return prepared;
}

- (IRIBedrockMesh *)makeDraw:(NSData *)constants atlas:(id<MTLTexture>)atlas
                         fade:(float)fade renderStage:(int32_t)stage {
    if (constants.length!=XyoClassicConstantsSize || !isfinite(fade) ||
        !atlas || atlas.device!=_geometry.indices.device) return nil;
    IRIBedrockMesh *draw=[IRIBedrockMesh new];
    draw.layout=_geometry.layout;
    draw.vertices=_geometry.vertices;
    draw.offsets=_geometry.offsets;
    draw.indices=_geometry.indices;
    draw.indexType=_geometry.indexType;
    draw.indexOffset=_geometry.indexOffset;
    draw.count=_geometry.count;
    draw.chunkVertexConstants=constants;
    draw.atlas=atlas;
    draw.fade=fade;
    draw.renderStage=stage;
    return draw;
}

- (IRIBedrockMesh *)drawWithConstants:(NSData *)constants atlas:(id<MTLTexture>)atlas
                                  fade:(float)fade renderStage:(int32_t)stage {
    if (_instances.stride) return nil;
    return [self makeDraw:constants atlas:atlas fade:fade renderStage:stage];
}

- (IRIBedrockMesh *)drawWithConstants:(NSData *)constants instanceStream:(NSData *)stream
                                 index:(NSUInteger)index atlas:(id<MTLTexture>)atlas
                                  fade:(float)fade renderStage:(int32_t)stage {
    float model[16];
    if (constants.length!=XyoClassicConstantsSize ||
        !XyoInstanceModel(&_instances,stream.bytes,stream.length,index,model)) return nil;
    NSMutableData *local=[constants mutableCopy];
    [local replaceBytesInRange:NSMakeRange(XyoClassicModelOffset,sizeof(model)) withBytes:model];
    return [self makeDraw:local atlas:atlas fade:fade renderStage:stage];
}
@end
