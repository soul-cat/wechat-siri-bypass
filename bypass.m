#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// ------ NSLog wrapper that writes to /tmp for debugging ------
static void logToFile(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    [msg writeToFile:@"/tmp/bypass_hook.log" atomically:NO encoding:NSUTF8StringEncoding error:nil];
    NSLog(@"%@", msg);
}

// ------ Hook +initialize to prevent Siri entitlement check ------
static IMP original_INPreferences_initialize = NULL;
static IMP original_INVocabulary_initialize = NULL;

static void hooked_INPreferences_initialize(id self, SEL _cmd) {
    logToFile(@"[bypass] INPreferences +initialize intercepted — BLOCKED");
    // Do NOT call original — this is where the crash happens
}

static void hooked_INVocabulary_initialize(id self, SEL _cmd) {
    logToFile(@"[bypass] INVocabulary +initialize intercepted — BLOCKED");
    // Do NOT call original
}

// ------ Also hook sharedPreferences as backup ------
@interface FakeIntents : NSObject
+ (id)sharedPreferences;
+ (id)sharedVocabulary;
@end

@implementation FakeIntents
+ (id)sharedPreferences {
    logToFile(@"[bypass] sharedPreferences hooked — returning nil");
    return nil;
}
+ (id)sharedVocabulary {
    logToFile(@"[bypass] sharedVocabulary hooked — returning nil");
    return nil;
}
@end

void swizzleClassMethod(Class origClass, SEL origSel, IMP newImp, IMP *origImpStore) {
    Method origMethod = class_getClassMethod(origClass, origSel);
    if (origMethod) {
        if (origImpStore) *origImpStore = method_getImplementation(origMethod);
        method_setImplementation(origMethod, newImp);
        logToFile(@"[bypass] Swizzled +[%@ %@]", NSStringFromClass(origClass), NSStringFromSelector(origSel));
    } else {
        logToFile(@"[bypass] FAILED to find +[%@ %@]", NSStringFromClass(origClass), NSStringFromSelector(origSel));
    }
}

__attribute__((constructor)) static void init(void) {
    logToFile(@"[bypass] ====== DYLIB LOADED ======");

    // 1. Hook INPreferences +initialize (the real crash source)
    Class prefClass = objc_getClass("INPreferences");
    if (prefClass) {
        logToFile(@"[bypass] Found INPreferences class");
        swizzleClassMethod(prefClass, @selector(initialize),
                          (IMP)hooked_INPreferences_initialize,
                          &original_INPreferences_initialize);
        // Also hook sharedPreferences as backup
        Method m1 = class_getClassMethod(prefClass, @selector(sharedPreferences));
        Method m2 = class_getClassMethod([FakeIntents class], @selector(sharedPreferences));
        if (m1 && m2) method_exchangeImplementations(m1, m2);
        logToFile(@"[bypass] Also swizzled sharedPreferences");
    } else {
        logToFile(@"[bypass] INPreferences class NOT FOUND");
    }

    // 2. Hook INVocabulary too
    Class vocabClass = objc_getClass("INVocabulary");
    if (vocabClass) {
        logToFile(@"[bypass] Found INVocabulary class");
        swizzleClassMethod(vocabClass, @selector(initialize),
                          (IMP)hooked_INVocabulary_initialize,
                          &original_INVocabulary_initialize);
        Method v1 = class_getClassMethod(vocabClass, @selector(sharedVocabulary));
        Method v2 = class_getClassMethod([FakeIntents class], @selector(sharedVocabulary));
        if (v1 && v2) method_exchangeImplementations(v1, v2);
    } else {
        logToFile(@"[bypass] INVocabulary class NOT FOUND");
    }

    logToFile(@"[bypass] ====== INIT COMPLETE ======");
}
