/* What src/retroui/uirelays/drivers/uikit_backend.m calls of UIKit, Foundation, Core Graphics, Core Text and Core
 * Animation, declared for a compiler that has none of Apple's headers: tools/uikitcheck.py reads the driver with
 * them on any computer -- a word misspelt, a call with a thing too few, a method of a class that has none, found here
 * and not on GitHub's Macs. Only names and types, as Apple's documentation gives them; nothing is built from it.
 *
 * Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net */
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#define API_AVAILABLE(...)
#define NS_OPTIONS(T, N) T N; enum
typedef bool BOOL;
typedef uint8_t UInt8;
#define YES __objc_yes
#define NO __objc_no
#define nil ((void *)0)
typedef struct objc_class *Class;
typedef struct objc_object { Class isa; } *id;
typedef struct objc_selector *SEL;
typedef long NSInteger;
typedef unsigned long NSUInteger;
typedef double CGFloat, NSTimeInterval, CFTimeInterval, CFAbsoluteTime;
typedef unsigned short unichar;
typedef struct { CGFloat x, y; } CGPoint;
typedef struct { CGFloat width, height; } CGSize;
typedef struct { CGPoint origin; CGSize size; } CGRect;
typedef struct { CGFloat top, left, bottom, right; } UIEdgeInsets;
typedef struct { NSUInteger location, length; } NSRange;
typedef struct { unsigned long state; id __unsafe_unretained *itemsPtr; unsigned long *mutationsPtr; unsigned long extra[5]; } NSFastEnumerationState;
extern const CGRect CGRectZero;
extern const CGPoint CGPointZero;
static inline CGRect CGRectMake(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { CGRect r = {{x, y}, {w, h}}; return r; }
static inline CGPoint CGPointMake(CGFloat x, CGFloat y) { CGPoint p = {x, y}; return p; }
static inline NSRange NSMakeRange(NSUInteger a, NSUInteger b) { NSRange r = {a, b}; return r; }
CGFloat CGRectGetWidth(CGRect r), CGRectGetHeight(CGRect r), CGRectGetMinY(CGRect r), CGRectGetMaxY(CGRect r);
#define MAX(a, b) ((a) > (b) ? (a) : (b))
#define MIN(a, b) ((a) < (b) ? (a) : (b))

/* ---- Foundation ---- */
@class NSString, NSArray, NSDictionary, NSNumber, NSException, NSURL, NSSet, UIView, UIWindow, UIScreen, UIWindowScene;
@class UIEvent, UITraitCollection, CADisplayLink, UIPress, UIPressesEvent, UIImage, UITouch, UIColor, CALayer;
@protocol NSObject
- (BOOL)respondsToSelector:(SEL)s;
- (BOOL)isKindOfClass:(Class)c;
- (Class)class;
- (id)performSelector:(SEL)s;
@end
@protocol NSCopying
@end
__attribute__((objc_root_class)) @interface NSObject <NSObject>
+ (instancetype)alloc;
+ (instancetype)new;
+ (Class)class;
+ (BOOL)instancesRespondToSelector:(SEL)s;
+ (BOOL)respondsToSelector:(SEL)s;
- (instancetype)init;
- (void)dealloc;
- (id)valueForKey:(NSString *)k;
- (void)performSelector:(SEL)s withObject:(id)o afterDelay:(NSTimeInterval)t;
+ (void)cancelPreviousPerformRequestsWithTarget:(id)t selector:(SEL)s object:(id)o;
@end
@interface NSObject (UIAccessibility)
@property (nonatomic) BOOL isAccessibilityElement;
@property (nonatomic, copy) NSString *accessibilityLabel, *accessibilityValue, *accessibilityHint;
@property (nonatomic) unsigned long long accessibilityTraits;
@property (nonatomic) CGRect accessibilityFrame;
@property (nonatomic) CGPoint accessibilityActivationPoint;
@property (nonatomic, copy) NSArray *accessibilityElements, *accessibilityCustomActions;
@property (nonatomic) BOOL accessibilityElementsHidden, accessibilityViewIsModal;
@end
@interface NSString : NSObject <NSCopying>
@property (readonly) NSUInteger length;
@property (readonly) const char *UTF8String, *fileSystemRepresentation;
- (NSArray *)componentsSeparatedByString:(NSString *)s;
+ (instancetype)stringWithUTF8String:(const char *)s;
+ (instancetype)string;
+ (instancetype)stringWithFormat:(NSString *)f, ...;
- (instancetype)initWithBytes:(const void *)b length:(NSUInteger)n encoding:(NSUInteger)e;
- (unichar)characterAtIndex:(NSUInteger)i;
- (BOOL)isEqualToString:(NSString *)s;
- (BOOL)containsString:(NSString *)s;
- (NSString *)substringWithRange:(NSRange)r;
- (NSString *)substringToIndex:(NSUInteger)i;
- (NSString *)substringFromIndex:(NSUInteger)i;
- (NSString *)stringByAppendingPathComponent:(NSString *)s;
- (BOOL)hasPrefix:(NSString *)s;
- (id)copy;
@end
@interface NSConstantString : NSString
@end
@interface NSMutableString : NSString
- (void)setString:(NSString *)s;
- (void)replaceCharactersInRange:(NSRange)r withString:(NSString *)s;
@end
enum { NSUTF8StringEncoding = 4 };
@interface NSValue : NSObject
@property (readonly) CGRect CGRectValue;
@end
@interface NSNumber : NSValue
+ (NSNumber *)numberWithInt:(int)v;
+ (NSNumber *)numberWithBool:(BOOL)v;
+ (NSNumber *)numberWithUnsignedInt:(unsigned)v;
@property (readonly) int intValue;
@property (readonly) unsigned unsignedIntValue;
@property (readonly) NSInteger integerValue;
@property (readonly) double doubleValue;
@property (readonly) BOOL boolValue;
@end
@interface NSException : NSObject
@end
@interface NSError : NSObject
@end
@interface NSArray<T> : NSObject
@property (readonly) NSUInteger count;
@property (readonly) T firstObject, lastObject;
- (T)objectAtIndexedSubscript:(NSUInteger)i;
+ (instancetype)arrayWithObjects:(const T *)o count:(NSUInteger)n;
+ (instancetype)arrayWithObject:(T)o;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id __unsafe_unretained *)b count:(NSUInteger)n;
@end
@interface NSMutableArray<T> : NSArray<T>
+ (instancetype)array;
+ (instancetype)arrayWithCapacity:(NSUInteger)n;
- (void)addObject:(T)o;
- (void)removeObjectAtIndex:(NSUInteger)i;
- (void)removeAllObjects;
@end
@interface NSSet<T> : NSObject
@property (readonly) NSUInteger count;
@property (readonly) T anyObject;
- (BOOL)containsObject:(T)o;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id __unsafe_unretained *)b count:(NSUInteger)n;
@end
@interface NSData : NSObject
+ (instancetype)dataWithBytes:(const void *)b length:(NSUInteger)n;
@property (readonly) NSUInteger length;
@property (readonly) const void *bytes;
@end
@interface NSDictionary<K, V> : NSObject
+ (instancetype)dictionaryWithObjects:(const V *)o forKeys:(const K *)k count:(NSUInteger)n;
- (V)objectForKeyedSubscript:(K)k;
@property (readonly) NSArray *allKeys;
@property (readonly) NSUInteger count;
- (NSUInteger)countByEnumeratingWithState:(NSFastEnumerationState *)s objects:(id __unsafe_unretained *)b count:(NSUInteger)n;
@end
@interface NSMutableDictionary<K, V> : NSDictionary<K, V>
+ (instancetype)dictionary;
+ (instancetype)dictionaryWithCapacity:(NSUInteger)n;
- (void)setObject:(V)v forKeyedSubscript:(K)k;
- (void)removeObjectForKey:(K)k;
@end
@interface NSURL : NSObject
@property (readonly) NSString *absoluteString, *path, *lastPathComponent;
@property (readonly, getter=isFileURL) BOOL fileURL;
- (BOOL)startAccessingSecurityScopedResource;
- (void)stopAccessingSecurityScopedResource;
+ (instancetype)URLWithString:(NSString *)s;
+ (instancetype)fileURLWithPath:(NSString *)s;
@end
@interface NSBundle : NSObject
@property (class, readonly) NSBundle *mainBundle;
@property (readonly) NSString *resourcePath, *bundlePath;
- (id)objectForInfoDictionaryKey:(NSString *)k;
@end
@interface NSFileManager : NSObject
@property (class, readonly) NSFileManager *defaultManager;
- (BOOL)createDirectoryAtPath:(NSString *)p withIntermediateDirectories:(BOOL)b attributes:(NSDictionary *)a error:(NSError **)e;
- (BOOL)copyItemAtPath:(NSString *)p toPath:(NSString *)t error:(NSError **)e;
- (BOOL)removeItemAtPath:(NSString *)p error:(NSError **)e;
@end
@interface NSUUID : NSObject
+ (instancetype)UUID;
@property (readonly) NSString *UUIDString;
@end
@interface NSNotification : NSObject
@property (readonly) NSString *name;
@property (readonly) NSDictionary *userInfo;
@end
@interface NSNotificationCenter : NSObject
@property (class, readonly) NSNotificationCenter *defaultCenter;
- (void)addObserver:(id)o selector:(SEL)s name:(NSString *)n object:(id)x;
@end
@interface NSRunLoop : NSObject
+ (NSRunLoop *)mainRunLoop;
@end
extern NSString *const NSRunLoopCommonModes, *const NSDefaultRunLoopMode;
typedef NSInteger NSComparisonResult;
enum { NSOrderedAscending = -1, NSOrderedSame, NSOrderedDescending };
enum { NSApplicationSupportDirectory = 14, NSUserDomainMask = 1 };
NSArray<NSString *> *NSSearchPathForDirectoriesInDomains(NSUInteger d, NSUInteger m, BOOL t);
NSString *NSTemporaryDirectory(void), *NSStringFromClass(Class c);
Class NSClassFromString(NSString *s);
SEL NSSelectorFromString(NSString *s);
void NSLog(NSString *f, ...);

/* ---- Core Foundation, Core Graphics, Core Text ---- */
typedef const void *CFTypeRef;
typedef const struct __CFString *CFStringRef;
typedef const struct __CFDictionary *CFDictionaryRef;
typedef const struct __CFAttributedString *CFAttributedStringRef;
typedef const struct __CFAllocator *CFAllocatorRef;
typedef struct __CFRunLoop *CFRunLoopRef;
typedef struct { int a; } CFDictionaryKeyCallBacks, CFDictionaryValueCallBacks;
extern const CFDictionaryKeyCallBacks kCFTypeDictionaryKeyCallBacks;
extern const CFDictionaryValueCallBacks kCFTypeDictionaryValueCallBacks;
extern const CFStringRef kCFRunLoopDefaultMode, kCTFontAttributeName, kCTForegroundColorAttributeName;
enum { kCFStringEncodingUTF8 = 0x08000100 };
void CFRelease(CFTypeRef t);
CFStringRef CFStringCreateWithBytes(CFAllocatorRef a, const uint8_t *b, long n, uint32_t e, unsigned char x);
CFDictionaryRef CFDictionaryCreate(CFAllocatorRef a, const void **k, const void **v, long n, const CFDictionaryKeyCallBacks *kc,
                                   const CFDictionaryValueCallBacks *vc);
CFAttributedStringRef CFAttributedStringCreate(CFAllocatorRef a, CFStringRef s, CFDictionaryRef d);
CFRunLoopRef CFRunLoopGetMain(void);
void CFRunLoopStop(CFRunLoopRef r);
int CFRunLoopRunInMode(CFStringRef m, CFTimeInterval t, unsigned char one);
typedef struct CGContext *CGContextRef;
typedef struct CGColorSpace *CGColorSpaceRef;
typedef struct CGColor *CGColorRef;
typedef struct CGImage *CGImageRef;
enum { kCGImageAlphaPremultipliedFirst = 2, kCGImageAlphaNoneSkipFirst = 6, kCGBitmapByteOrder32Little = 2 << 12 };
CGColorSpaceRef CGColorSpaceCreateDeviceRGB(void);
CGContextRef CGBitmapContextCreate(void *p, size_t w, size_t h, size_t bits, size_t row, CGColorSpaceRef s, uint32_t info);
CGImageRef CGBitmapContextCreateImage(CGContextRef c);
void CGImageRelease(CGImageRef i), CGContextRelease(CGContextRef c), CGColorRelease(CGColorRef c);
CGColorRef CGColorCreate(CGColorSpaceRef s, const CGFloat *c);
void CGContextTranslateCTM(CGContextRef c, CGFloat x, CGFloat y), CGContextScaleCTM(CGContextRef c, CGFloat x, CGFloat y);
void CGContextSetTextPosition(CGContextRef c, CGFloat x, CGFloat y), CGContextFillRect(CGContextRef c, CGRect r);
void CGContextSetRGBFillColor(CGContextRef c, CGFloat r, CGFloat g, CGFloat b, CGFloat a);
void CGContextSaveGState(CGContextRef c), CGContextRestoreGState(CGContextRef c), CGContextClipToRect(CGContextRef c, CGRect r);
typedef const struct __CTFont *CTFontRef;
typedef const struct __CTLine *CTLineRef;
enum { kCTFontUIFontSystem = 2 };
CTFontRef CTFontCreateUIFontForLanguage(uint32_t t, CGFloat size, CFStringRef l);
typedef uint32_t CTFontSymbolicTraits;
enum { kCTFontTraitItalic = 1 << 0, kCTFontTraitBold = 1 << 1 };
CTFontRef CTFontCreateCopyWithSymbolicTraits(CTFontRef f, CGFloat size, const void *m, CTFontSymbolicTraits v, CTFontSymbolicTraits mask);
CGFloat CTFontGetAscent(CTFontRef f), CTFontGetDescent(CTFontRef f), CTFontGetLeading(CTFontRef f);
CTLineRef CTLineCreateWithAttributedString(CFAttributedStringRef s);
double CTLineGetTypographicBounds(CTLineRef l, CGFloat *a, CGFloat *d, CGFloat *g);
void CTLineDraw(CTLineRef l, CGContextRef c);

/* ---- Core Animation ---- */
@interface CALayer : NSObject
@property (copy) NSString *magnificationFilter, *contentsGravity;
@property CGFloat contentsScale;
@property (strong) id contents;
@property (getter=isOpaque) BOOL opaque;
@property CGRect bounds;
@end
extern NSString *const kCAFilterNearest, *const kCAGravityResize;
@interface CATransaction : NSObject
+ (void)begin;
+ (void)commit;
+ (void)setDisableActions:(BOOL)b;
@end
typedef struct { float minimum, maximum, preferred; } CAFrameRateRange;
extern const CAFrameRateRange CAFrameRateRangeDefault;
CAFrameRateRange CAFrameRateRangeMake(float a, float b, float c);
@interface CADisplayLink : NSObject
+ (CADisplayLink *)displayLinkWithTarget:(id)t selector:(SEL)s;
- (void)addToRunLoop:(NSRunLoop *)r forMode:(NSString *)m;
@property (getter=isPaused) BOOL paused;
@property CAFrameRateRange preferredFrameRateRange;
@end

/* ---- UIKit ---- */
@protocol UIInteraction <NSObject>
@end
@interface UITraitCollection : NSObject
@property (readonly) CGFloat displayScale;
@end
@interface UIColor : NSObject
@property (class, readonly) UIColor *whiteColor, *clearColor, *blackColor;
@end
@interface UITextInputAssistantItem : NSObject
@property (copy) NSArray *leadingBarButtonGroups, *trailingBarButtonGroups;
@end
@interface UIResponder : NSObject
- (BOOL)becomeFirstResponder;
- (BOOL)resignFirstResponder;
@property (readonly) BOOL canBecomeFirstResponder, isFirstResponder;
@property (readonly, strong) UIView *inputView;
- (void)reloadInputViews;
- (BOOL)canPerformAction:(SEL)a withSender:(id)s;
- (void)pressesBegan:(NSSet<UIPress *> *)p withEvent:(UIPressesEvent *)e;
- (void)pressesEnded:(NSSet<UIPress *> *)p withEvent:(UIPressesEvent *)e;
- (void)touchesBegan:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e;
- (void)touchesMoved:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e;
- (void)touchesEnded:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e;
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e;
@property (readonly, strong) UITextInputAssistantItem *inputAssistantItem;
@end
@interface UIScreen : NSObject
@property (class, readonly) UIScreen *mainScreen;
@property (readonly) CGRect bounds;
@property (readonly) CGFloat scale;
@property (readonly) NSInteger maximumFramesPerSecond;
@property (readonly) UITraitCollection *traitCollection;
@end
@interface UIGestureRecognizer : NSObject
- (instancetype)initWithTarget:(id)t action:(SEL)a;
- (CGPoint)locationInView:(UIView *)v;
@property (readonly) NSInteger state;
@property (copy) NSArray<NSNumber *> *allowedTouchTypes;
@property (readonly) NSInteger modifierFlags;
@end
enum { UIGestureRecognizerStateBegan = 1, UIGestureRecognizerStateChanged, UIGestureRecognizerStateEnded, UIGestureRecognizerStateCancelled };
@interface UIHoverGestureRecognizer : UIGestureRecognizer
@end
@interface UIPanGestureRecognizer : UIGestureRecognizer
@property NSInteger allowedScrollTypesMask;
- (CGPoint)translationInView:(UIView *)v;
- (void)setTranslation:(CGPoint)p inView:(UIView *)v;
@end
enum { UIScrollTypeMaskDiscrete = 1, UIScrollTypeMaskContinuous = 2 };
typedef NSInteger UIKeyModifierFlags;
enum { UIKeyModifierShift = 1 << 17, UIKeyModifierControl = 1 << 18, UIKeyModifierAlternate = 1 << 19, UIKeyModifierCommand = 1 << 20 };
@interface UIView : UIResponder
- (instancetype)initWithFrame:(CGRect)f;
@property (class, readonly) Class layerClass;
@property (class, readonly) BOOL requiresConstraintBasedLayout;
@property (readonly, strong) CALayer *layer;
@property (readonly) UIWindow *window;
@property (readonly) UITraitCollection *traitCollection;
@property (readonly, copy) NSArray<UIView *> *subviews;
@property (copy) NSArray<id<UIInteraction>> *interactions;
@property CGRect frame, bounds;
@property (copy) UIColor *backgroundColor;
@property (getter=isMultipleTouchEnabled) BOOL multipleTouchEnabled;
@property (getter=isUserInteractionEnabled) BOOL userInteractionEnabled;
@property (getter=isHidden) BOOL hidden;
@property (getter=isOpaque) BOOL opaque;
@property CGFloat contentScaleFactor;
@property NSUInteger autoresizingMask;
@property (readonly) UIEdgeInsets safeAreaInsets;
- (void)layoutSubviews;
- (void)safeAreaInsetsDidChange;
- (void)didMoveToWindow;
- (void)setNeedsUpdateConstraints;
- (void)updateConstraints;
- (void)addSubview:(UIView *)v;
- (void)insertSubview:(UIView *)v atIndex:(NSInteger)i;
- (void)removeFromSuperview;
- (void)addGestureRecognizer:(UIGestureRecognizer *)g;
- (void)addInteraction:(id<UIInteraction>)i;
- (CGRect)convertRect:(CGRect)r toView:(UIView *)v;
@end
enum { UIViewAutoresizingFlexibleWidth = 2, UIViewAutoresizingFlexibleHeight = 16 };
@interface UIPopoverPresentationController : NSObject
@property (strong) UIView *sourceView;
@property CGRect sourceRect;
@end
@interface UIViewController : UIResponder
@property (strong) UIView *view;
- (void)loadView;
- (void)loadViewIfNeeded;
- (void)setNeedsStatusBarAppearanceUpdate;
- (void)setNeedsUpdateOfHomeIndicatorAutoHidden;
@property (readonly) UIViewController *presentedViewController;
@property (readonly) UIPopoverPresentationController *popoverPresentationController;
- (void)presentViewController:(UIViewController *)c animated:(BOOL)a completion:(void (^)(void))done;
@end
@interface UIActivityViewController : UIViewController
- (instancetype)initWithActivityItems:(NSArray *)i applicationActivities:(NSArray *)a;
@end
@interface UIWindow : UIView
- (instancetype)initWithWindowScene:(UIWindowScene *)s;
@property (strong) UIScreen *screen;
@property (strong) UIViewController *rootViewController;
@property (weak) UIWindowScene *windowScene;
- (void)makeKeyAndVisible;
@end
typedef NSInteger UIStatusBarStyle;
enum { UIStatusBarStyleDefault, UIStatusBarStyleLightContent, UIStatusBarStyleDarkContent = 3 };
typedef NSUInteger UIInterfaceOrientationMask;
enum { UIInterfaceOrientationMaskAll = 30 };
@protocol UIApplicationDelegate <NSObject>
@end
@interface UIApplication : UIResponder
@property (class, readonly) UIApplication *sharedApplication;
@property (assign) id<UIApplicationDelegate> delegate;
- (void)openURL:(NSURL *)u options:(NSDictionary *)o completionHandler:(void (^)(BOOL ok))done;
- (BOOL)canOpenURL:(NSURL *)u;
@end
extern NSString *const UIApplicationLaunchOptionsURLKey, *const UIApplicationDidReceiveMemoryWarningNotification;
int UIApplicationMain(int argc, char *argv[], NSString *a, NSString *d);
@interface UISceneSession : NSObject
@end
@interface UIOpenURLContext : NSObject
@property (readonly, copy) NSURL *URL;
@end
@interface UISceneConnectionOptions : NSObject
@property (readonly, copy) NSSet<UIOpenURLContext *> *URLContexts;
@end
@interface UIScene : UIResponder
@end
@interface UIWindowScene : UIScene
@property (readonly) UIScreen *screen;
@end
@protocol UISceneDelegate <NSObject>
@optional
- (void)scene:(UIScene *)s willConnectToSession:(UISceneSession *)x options:(UISceneConnectionOptions *)o;
- (void)scene:(UIScene *)s openURLContexts:(NSSet<UIOpenURLContext *> *)c;
- (void)sceneDidDisconnect:(UIScene *)s;
- (void)sceneDidBecomeActive:(UIScene *)s;
- (void)sceneWillResignActive:(UIScene *)s;
- (void)sceneWillEnterForeground:(UIScene *)s;
- (void)sceneDidEnterBackground:(UIScene *)s;
@end
@protocol UIWindowSceneDelegate <UISceneDelegate>
@optional
@property (strong, nonatomic) UIWindow *window;
@end
@interface UIEvent : NSObject
@property (readonly) UIKeyModifierFlags modifierFlags;
@property (readonly) NSInteger buttonMask;
- (NSArray<UITouch *> *)coalescedTouchesForTouch:(UITouch *)t;
@property (nonatomic, readonly) NSSet<UITouch *> *allTouches;
@end
enum { UIEventButtonMaskSecondary = 2 };
typedef enum { UITouchPhaseBegan, UITouchPhaseMoved, UITouchPhaseStationary, UITouchPhaseEnded, UITouchPhaseCancelled } UITouchPhase;
@interface UITouch : NSObject
@property (nonatomic, readonly) UITouchPhase phase;
@property (readonly) NSInteger type;
@property (readonly) NSUInteger tapCount;
@property (readonly) CGFloat force, maximumPossibleForce, altitudeAngle;
- (CGPoint)locationInView:(UIView *)v;
- (CGPoint)preciseLocationInView:(UIView *)v;
- (CGFloat)azimuthAngleInView:(UIView *)v;
@end
enum { UITouchTypeDirect, UITouchTypeIndirect, UITouchTypePencil, UITouchTypeIndirectPointer };
@interface UIKey : NSObject
@property (readonly) UIKeyModifierFlags modifierFlags;
@property (readonly) long keyCode;
@end
@interface UIPress : NSObject
@property (readonly) UIKey *key;
@end
@interface UIPressesEvent : UIEvent
@end
@interface UIPasteboard : NSObject
@property (class, readonly) UIPasteboard *generalPasteboard;
@property (copy) NSString *string;
@property (readonly) BOOL hasStrings;
@property (copy) NSArray *items;
- (NSData *)dataForPasteboardType:(NSString *)t;
@end
@interface UIImage : NSObject
+ (UIImage *)imageWithContentsOfFile:(NSString *)p;
+ (UIImage *)imageWithData:(id)d;
@property (readonly) CGSize size;
@property (readonly) CGFloat scale;
- (void)drawInRect:(CGRect)r;
@end
void UIGraphicsPushContext(CGContextRef c), UIGraphicsPopContext(void);
extern NSString *const UIKeyboardWillChangeFrameNotification, *const UIKeyboardWillHideNotification, *const UIKeyboardFrameEndUserInfoKey;

/* the pointer of an iPad's mouse */
@class UIPointerInteraction, UIPointerRegion, UIPointerStyle, UIPointerShape, UIPointerRegionRequest;
@protocol UIPointerInteractionDelegate <NSObject>
@end
@interface UIPointerInteraction : NSObject <UIInteraction>
- (instancetype)initWithDelegate:(id<UIPointerInteractionDelegate>)d;
- (void)invalidate;
@end
@interface UIPointerRegion : NSObject
+ (instancetype)regionWithRect:(CGRect)r identifier:(id)i;
@end
@interface UIPointerRegionRequest : NSObject
@property (readonly) CGPoint location;
@end
@interface UIPointerShape : NSObject
+ (instancetype)beamWithPreferredLength:(CGFloat)l axis:(NSUInteger)a;
+ (instancetype)shapeWithRoundedRect:(CGRect)r;
@end
enum { UIAxisNeither = 0, UIAxisHorizontal = 1, UIAxisVertical = 2 };
@interface UIPointerStyle : NSObject
+ (instancetype)styleWithShape:(UIPointerShape *)s constrainedAxes:(NSUInteger)a;
+ (instancetype)hiddenPointerStyle;
@end

/* text input */
typedef NSInteger UIKeyboardType, UIReturnKeyType, UITextAutocorrectionType, UITextAutocapitalizationType, UITextSpellCheckingType;
enum { UIKeyboardTypeDefault, UIKeyboardTypeURL = 3, UIKeyboardTypeNumberPad, UIKeyboardTypePhonePad, UIKeyboardTypeEmailAddress = 7,
       UIKeyboardTypeDecimalPad };
enum { UIReturnKeyDefault, UIReturnKeyGo, UIReturnKeyNext = 4, UIReturnKeySearch = 6, UIReturnKeySend, UIReturnKeyDone = 9 };
enum { UITextAutocorrectionTypeDefault, UITextAutocorrectionTypeNo, UITextAutocorrectionTypeYes };
enum { UITextAutocapitalizationTypeNone, UITextAutocapitalizationTypeWords, UITextAutocapitalizationTypeSentences,
       UITextAutocapitalizationTypeAllCharacters };
enum { UITextSpellCheckingTypeDefault, UITextSpellCheckingTypeNo };
typedef NSInteger UITextStorageDirection, UITextLayoutDirection, NSWritingDirection;
enum { UITextLayoutDirectionRight = 2, UITextLayoutDirectionLeft, UITextLayoutDirectionUp, UITextLayoutDirectionDown };
enum { NSWritingDirectionNatural = -1 };
@interface UITextPosition : NSObject
@end
@interface UITextRange : NSObject
@property (readonly, getter=isEmpty) BOOL empty;
@property (readonly) UITextPosition *start, *end;
@end
@interface UITextSelectionRect : NSObject
@end
@protocol UITextInputTokenizer <NSObject>
@end
@protocol UITextInputDelegate <NSObject>
- (void)selectionWillChange:(id)i;
- (void)selectionDidChange:(id)i;
- (void)textWillChange:(id)i;
- (void)textDidChange:(id)i;
@end
@protocol UITextInputTraits <NSObject>
@end
@protocol UIKeyInput <UITextInputTraits>
@property (readonly) BOOL hasText;
- (void)insertText:(NSString *)t;
- (void)deleteBackward;
@end
@protocol UITextInput <UIKeyInput>
- (NSString *)textInRange:(UITextRange *)r;
- (void)replaceRange:(UITextRange *)r withText:(NSString *)t;
@property (readwrite, copy) UITextRange *selectedTextRange;
@property (readonly) UITextRange *markedTextRange;
@property (nonatomic, copy) NSDictionary *markedTextStyle;
- (void)setMarkedText:(NSString *)t selectedRange:(NSRange)r;
- (void)unmarkText;
@property (readonly) UITextPosition *beginningOfDocument, *endOfDocument;
@property (nonatomic, weak) id<UITextInputDelegate> inputDelegate;
@property (readonly) id<UITextInputTokenizer> tokenizer;
- (CGRect)firstRectForRange:(UITextRange *)r;
- (CGRect)caretRectForPosition:(UITextPosition *)p;
@end
@interface UITextInputStringTokenizer : NSObject <UITextInputTokenizer>
- (instancetype)initWithTextInput:(UIResponder<UITextInput> *)i;
@end

/* screen readers */
typedef unsigned long long UIAccessibilityTraits;
extern UIAccessibilityTraits UIAccessibilityTraitNone, UIAccessibilityTraitButton, UIAccessibilityTraitLink, UIAccessibilityTraitImage,
  UIAccessibilityTraitSelected, UIAccessibilityTraitStaticText, UIAccessibilityTraitHeader, UIAccessibilityTraitNotEnabled,
  UIAccessibilityTraitAdjustable, UIAccessibilityTraitUpdatesFrequently, UIAccessibilityTraitSearchField;
typedef uint32_t UIAccessibilityNotifications;
extern UIAccessibilityNotifications UIAccessibilityLayoutChangedNotification, UIAccessibilityAnnouncementNotification;
void UIAccessibilityPostNotification(UIAccessibilityNotifications n, id a);
BOOL UIAccessibilityIsVoiceOverRunning(void);
CGRect UIAccessibilityConvertFrameToScreenCoordinates(CGRect r, UIView *v);
@interface UIAccessibilityElement : UIResponder
- (instancetype)initWithAccessibilityContainer:(id)c;
@property (copy) NSString *accessibilityIdentifier;
@end
@interface UIAccessibilityCustomAction : NSObject
- (instancetype)initWithName:(NSString *)n target:(id)t selector:(SEL)s;
- (instancetype)initWithName:(NSString *)n actionHandler:(BOOL (^)(UIAccessibilityCustomAction *a))h;
@property (copy) NSString *name;
@end
