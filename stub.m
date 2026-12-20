#import <Foundation/Foundation.h>
__attribute__((constructor)) static void s(void){ NSLog(@"[stub] loaded"); }
