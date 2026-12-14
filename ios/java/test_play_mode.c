#include "PlayMode.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    assert(XyoResolvePlayMode(XyoIdentityGuest)==XyoPlayTrial);
    assert(XyoResolvePlayMode(XyoIdentityOffline)==XyoPlayOffline);
    assert(XyoResolvePlayMode(XyoIdentityEly)==XyoPlayOffline);
    assert(XyoResolvePlayMode(XyoIdentityMicrosoft)==XyoPlayMicrosoft);
    assert(XyoResolvePlayMode(XyoIdentityUnknown)==XyoPlayUnavailable);
    assert(XyoResolvePlayMode((XyoIdentity)100)==XyoPlayUnavailable);
    puts("Guest, Offline, Ely.by, Microsoft and invalid profile checks passed");
}
