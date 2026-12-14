#pragma once

// USB HID keyboard usage to GLFW 3 key codes. UIKey.characters carries the
// actual Unicode text separately, independent of the hardware keyboard layout.
static inline int XyoGLFWKey(unsigned hid) {
    if (hid >= 4 && hid <= 29) return 'A' + hid - 4;
    if (hid >= 30 && hid <= 38) return '1' + hid - 30;
    if (hid >= 58 && hid <= 69) return 290 + hid - 58;
    if (hid >= 89 && hid <= 97) return 321 + hid - 89;
    static const unsigned short special[232] = {
        [39]='0',[40]=257,[41]=256,[42]=259,[43]=258,[44]=' ',
        [45]='-',[46]='=',[47]='[',[48]=']',[49]=92,[50]=92,
        [51]=59,[52]=39,[53]=96,[54]=44,[55]=46,[56]=47,[57]=280,
        [70]=283,[71]=281,[72]=284,[73]=260,[74]=268,[75]=266,[76]=261,
        [77]=269,[78]=267,[79]=262,[80]=263,[81]=264,[82]=265,[83]=282,
        [84]=331,[85]=332,[86]=333,[87]=334,[88]=335,[98]=320,[99]=330,
        [100]=161,[101]=348,[103]=336,
        [224]=341,[225]=340,[226]=342,[227]=343,
        [228]=345,[229]=344,[230]=346,[231]=347
    };
    return hid < 232 ? special[hid] : 0;
}
