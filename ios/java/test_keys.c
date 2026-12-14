// Run with clang -std=c11 -Wall -Wextra -Werror ios/java/test_keys.c -o build/java-work/test_keys.
#include "GameKeys.h"
#include <assert.h>

int main(void) {
    assert(XyoGLFWKey(26)=='W' && XyoGLFWKey(4)=='A');
    assert(XyoGLFWKey(22)=='S' && XyoGLFWKey(7)=='D');
    assert(XyoGLFWKey(8)=='E' && XyoGLFWKey(20)=='Q');
    assert(XyoGLFWKey(41)==256 && XyoGLFWKey(42)==259);
    assert(XyoGLFWKey(44)==32 && XyoGLFWKey(40)==257);
    assert(XyoGLFWKey(224)==341 && XyoGLFWKey(225)==340);
    assert(XyoGLFWKey(62)==294 && XyoGLFWKey(69)==301);
    assert(XyoGLFWKey(79)==262 && XyoGLFWKey(80)==263);
    assert(XyoGLFWKey(81)==264 && XyoGLFWKey(82)==265);
    for (unsigned i=0; i<9; ++i) assert(XyoGLFWKey(30+i)==(int)('1'+i));
    for (unsigned i=0; i<4096; ++i) {
        assert(XyoGLFWKey(i) >= 0 && XyoGLFWKey(i) <= 348);
        if (i>=232) assert(!XyoGLFWKey(i));
    }
    return 0;
}
