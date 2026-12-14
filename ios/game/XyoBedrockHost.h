#import <XyoLauncherKit/XyoLauncherKit.h>
#include "XyoWorldData.h"

NS_ASSUME_NONNULL_BEGIN

/// A host-side controller for the game's app target. Use as the initial controller
/// before the game view is mounted. The renderer retains only a weak reference.
@interface XyoBedrockHost : UIViewController <XyoGameHost>
+ (nullable instancetype)rootWithGame:(UIViewController *)game
                           gameVersion:(NSString *)version
                                device:(id<MTLDevice>)device
                                 error:(NSError * _Nullable * _Nullable)error;
@property(atomic,copy,readonly,nullable) NSString *selectedPackID;
/// Run on the main thread after draining the render queue and stopping game input.
- (void)returnToLauncher:(nullable NSError *)problem;

/// Use the six independent visibility lists from the camera and light frusta.
/// Terrain must be nonempty. Other lists may be empty. Keep the draw data
/// immutable until GPU completion. Supply game-specific uniforms in environment.
/// Call before the HUD and before scheduling presentation. The game owns commit.
/// NO without an error means use the normal renderer while the selected ZIP is
/// being prepared for a new dimension, or when shader packs are disabled.
/// Discard the uncommitted buffer on error.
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
              error:(NSError * _Nullable * _Nullable)error;
@end

/// Prepare once per classic chunk mesh and pack-specific block mapping.
/// The game supplies the original descriptor, stream offsets and triangle indices.
@interface XyoChunkGeometry : NSObject
+ (nullable instancetype)prepareLayout:(MTLVertexDescriptor *)layout
                              buffers:(NSDictionary<NSNumber *,id<MTLBuffer>> *)buffers
                              offsets:(NSDictionary<NSNumber *,NSNumber *> *)offsets
                          vertexCount:(NSUInteger)vertexCount
                              indices:(id<MTLBuffer>)indices
                            indexType:(MTLIndexType)indexType
                          indexOffset:(NSUInteger)offset
                                faces:(const IRIClassicFace *)faces
                            faceCount:(NSUInteger)count
                                error:(NSError * _Nullable * _Nullable)error;
/// Non-instanced input only. Reuse geometry and snapshot the chunk transform.
- (nullable IRIBedrockMesh *)drawWithConstants:(NSData *)constants
                                         atlas:(id<MTLTexture>)atlas
                                          fade:(float)fade
                                   renderStage:(int32_t)stage;
/// For instanced RenderChunk, pass the CPU snapshot of the bound instance
/// stream, starting at its buffer offset. Include the base instance in index.
/// Reuse the prepared geometry once per instance, in the original draw order.
- (nullable IRIBedrockMesh *)drawWithConstants:(NSData *)constants
                                instanceStream:(NSData *)stream
                                         index:(NSUInteger)index
                                         atlas:(id<MTLTexture>)atlas
                                          fade:(float)fade
                                   renderStage:(int32_t)stage;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
@end
NS_ASSUME_NONNULL_END
