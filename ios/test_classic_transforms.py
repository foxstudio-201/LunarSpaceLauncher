"""Exercise the public chunk transform using the header from the clean source ZIP build."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile

DRIVER=r'''
#include "XyoWorldData.h"
#include <algorithm>
#include <array>
#include <cassert>
#include <cstdio>
#include <random>
#include <limits>

static float next(std::mt19937 &r) {
    return (static_cast<int>(r()%8193)-4096)/32.0f;
}

int main() {
    std::mt19937 random(20261214);
    std::array<float,16> model{};
    std::array<unsigned char,8192> bytes{};
    std::array<unsigned,3> permutation={0,1,2};
    unsigned ok=0;
    do {
        for (unsigned i=0;i<2048;i++) {
            for (size_t n=0;n<bytes.size();++n) bytes[n]=0x55;
            const size_t stride=48+4*(random()%32);
            const size_t padding=random()%(stride-47);
            const size_t base=random()%16;
            const size_t index=random()%32;
            const size_t last=index*stride+padding+48;
            XyoInstanceLayout layout={stride,{}};
            float block[3][4];
            for (unsigned row=0;row<3;row++) {
                layout.rows[row]=padding+permutation[row]*16;
                for (float &v:block[row]) v=next(random);
                memcpy(bytes.data()+base+stride*index+layout.rows[row],block[row],16);
            }
            const auto before=bytes;
            const auto *start=bytes.data()+base;
            assert(XyoInstanceModel(&layout,start,last,index,model.data()));
            assert(model[3]==0 && model[7]==0 && model[11]==0 && model[15]==1);
            float point[4]={next(random),next(random),next(random),1};
            for(unsigned row=0;row<3;row++) {
                double expected=0,actual=0;
                for(unsigned k=0;k<4;k++) {
                    assert(model[4*k+row]==block[row][k]);
                    expected+=static_cast<double>(point[k])*block[row][k];
                    actual+=static_cast<double>(point[k])*model[4*k+row];
                }
                assert(expected==actual);
            }
            const auto saved=model;
            assert(!XyoInstanceModel(&layout,start,last-1,index,model.data()));
            assert(!XyoInstanceModel(&layout,start,last,index+1,model.data()));
            assert(!XyoInstanceModel(&layout,start,last,SIZE_MAX,model.data()));
            auto other=layout;
            other.rows[2]=other.rows[1]+1;
            assert(!XyoInstanceModel(&other,start,last,index,model.data()));
            assert(saved==model && before==bytes);
            float invalid=std::numeric_limits<float>::quiet_NaN();
            memcpy(bytes.data()+base+stride*index+layout.rows[i%3]+(i%4)*4,&invalid,4);
            assert(!XyoInstanceModel(&layout,start,last,index,model.data()));
            assert(saved==model);
            ok++;
        }
    } while(std::next_permutation(permutation.begin(),permutation.end()));
    std::printf("%u\n",ok);
}
'''


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--header-dir",type=Path,default=Path("ios/game"))
    args=parser.parse_args()
    if (args.header_dir/"XyoWorldData.h").read_bytes()!=(Path("ios/game")/"XyoWorldData.h").read_bytes():
        raise ValueError("Clean export and workspace have different transform headers")
    with tempfile.TemporaryDirectory() as tmp:
        exe=Path(tmp)/"transform"
        subprocess.run(["clang++","-std=c++17","-fuse-ld=lld","-O1","-Wall","-Wextra","-Werror",
                        "-fsanitize=address,undefined","-fno-sanitize-recover=all","-I",args.header_dir,
                        "-x","c++","-","-o",exe],input=DRIVER.encode(),check=True)
        ok=int(subprocess.check_output([exe]))
        if ok!=12288:
            raise ValueError("Not all orderings were checked")
    result=dict(valid=ok,invalid=5*ok,seed=20261214,header_dir=str(args.header_dir),
                target="WSL CPU",sanitizers=["address","undefined"],game_input=False,metal=False)
    Path("build/game-host/transform-check.json").write_text(json.dumps(result,indent=2)+"\n")
    print(result)


if __name__=="__main__":
    main()
