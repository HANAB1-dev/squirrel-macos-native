#import "Zhong.h"

int main(int argc, char **argv) {
    @autoreleasepool {
        return argc == 2 ? writeZhong(argv[1], false) : 2;
    }
}
