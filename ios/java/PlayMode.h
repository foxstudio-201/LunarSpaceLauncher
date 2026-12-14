#ifndef XYO_PLAY_MODE_H
#define XYO_PLAY_MODE_H

typedef enum {
    XyoIdentityUnknown, XyoIdentityGuest, XyoIdentityOffline, XyoIdentityEly, XyoIdentityMicrosoft
} XyoIdentity;
typedef enum {
    XyoPlayUnavailable, XyoPlayTrial, XyoPlayOffline, XyoPlayMicrosoft
} XyoPlayMode;

// Only a guest plays the demo. Provider sessions and gameplay mode
// are independent. Missing or inconsistent profiles fail closed.
static inline XyoPlayMode XyoResolvePlayMode(XyoIdentity provider) {
    switch(provider) {
        case XyoIdentityGuest: return XyoPlayTrial;
        case XyoIdentityOffline:
        case XyoIdentityEly: return XyoPlayOffline;
        case XyoIdentityMicrosoft: return XyoPlayMicrosoft;
        default: return XyoPlayUnavailable;
    }
}
#endif
