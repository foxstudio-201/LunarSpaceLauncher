// Compile/link only. This fixture has no scene data and is never installed.
#import <XyoBedrockHost.h>

UIViewController *HostLinkTest(UIViewController *game, id<MTLDevice> device, NSError **error) {
    return [XyoBedrockHost rootWithGame:game gameVersion:@"1.26.52.03" device:device error:error];
}

int main(void) { return 0; }
