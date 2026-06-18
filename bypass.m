#import <Foundation/Foundation.h>
#import <objc/runtime.h>

@interface Fake : NSObject
+ (id)sharedPreferences;
@end

@implementation Fake
+ (id)sharedPreferences { return nil; }
@end

void swizzleClass(Class a, SEL x, Class b, SEL y) {
    Method m1 = class_getClassMethod(a, x);
    Method m2 = class_getClassMethod(b, y);
    if (m1 && m2) method_exchangeImplementations(m1, m2);
}

__attribute__((constructor)) static void init(void) {
    Class c = objc_getClass("INPreferences");
    if (c) swizzleClass(c, @selector(sharedPreferences), [Fake class], @selector(sharedPreferences));
}
