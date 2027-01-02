#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "SGRKit.h"
#import "SGRLeadingStar.h"

static const CGFloat kStarSide = 10, kStarCenter = 8, kRankGap = 1;
static char kStarOwner, kHiddenControl, kStarVisibility;

BOOL SGRLeadingStarFits(UIView *row, UIView *rank) {
    BOOL rtl = row.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    // A chart's rank label extends outside its leading element, into the margin.
    return !SGFirstView(rank, ^BOOL(UIView *v) {
        if (CGRectIsEmpty(v.bounds)) return NO;
        for (UIView *part = v; part && part != row; part = part.superview)
            if (part.hidden || part.alpha <= .01) return NO;
        CGRect box = [v convertRect:v.bounds toView:row];
        CGFloat inset = rtl ? CGRectGetMaxX(row.bounds) - CGRectGetMaxX(box) : CGRectGetMinX(box) - CGRectGetMinX(row.bounds);
        return inset < kStarCenter + kStarSide / 2 + kRankGap;
    });
}

BOOL SGRSavedControl(UIView *view) {
    NSString *key = view.accessibilityIdentifier;
    return [key hasPrefix:@"Components.UI.AddToButton"] || ([key isEqual:@"Components.UI.AddedToButton"] && SGRLeadingStarOn()) ||
           [key isEqual:@"Components.UI.CurationButton"] || [key isEqual:@"Components.UI.CurateUndoButton"];
}

@interface SGRHiddenControl : NSObject
@property(nonatomic) BOOL interactive, accessible;
@property(nonatomic, strong) CALayer *original, *blank;
@end
@implementation SGRHiddenControl @end

BOOL SGRLeadingStarSuppresses(UIView *control) {
    return objc_getAssociatedObject(control, &kHiddenControl) != nil;
}

static void suppress(UIView *control, BOOL saved) {
    SGRHiddenControl *state = objc_getAssociatedObject(control, &kHiddenControl);
    if (saved) {
        if (!state) {
            state = [SGRHiddenControl new];
            state.interactive = control.userInteractionEnabled;
            state.accessible = control.isAccessibilityElement;
            state.blank = [CALayer layer];
            objc_setAssociatedObject(control, &kHiddenControl, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        // Mask both the native animation and its replacement without changing Spotify's hidden/alpha signals.
        if (control.layer.mask != state.blank) {
            state.original = control.layer.mask;
            control.layer.mask = state.blank;
        }
        if (control.userInteractionEnabled) control.userInteractionEnabled = NO;
        if (control.isAccessibilityElement) control.isAccessibilityElement = NO;
    } else if (state) {
        if (control.layer.mask == state.blank) control.layer.mask = state.original;
        control.userInteractionEnabled = state.interactive;
        control.isAccessibilityElement = state.accessible;
        objc_setAssociatedObject(control, &kHiddenControl, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

@interface SGRStarRow : NSObject
@property(nonatomic, weak) UIView *row, *cell;
@property(nonatomic, strong) NSHashTable<UIView *> *controls;
@property(nonatomic, strong) UIImageView *star;
@property(nonatomic) BOOL liked;
- (void)watch:(UIView *)control;
- (void)update;
- (void)refresh;
- (void)detach;
@end

@implementation SGRStarRow
- (void)watch:(UIView *)control {
    if ([_controls containsObject:control]) return;
    [_controls addObject:control];
    __weak typeof(self) weak = self;
    SGRObserveVisibilityForKey(control, &kStarVisibility, ^{ [weak refresh]; });
}
- (void)detach {
    for (UIView *control in _controls) {
        SGRObserveVisibilityForKey(control, &kStarVisibility, nil);
        suppress(control, NO);
    }
    [_star removeFromSuperview];
    objc_setAssociatedObject(_row, &kStarOwner, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
- (void)refresh {
    BOOL shown = _star.superview != nil;
    [self update];
    if (shown != (_star.superview != nil)) [_cell setNeedsLayout];
}
- (void)update {
    UIView *row = _row;
    BOOL shown = _liked;
    for (UIView *control in _controls.allObjects) {
        if (![control isDescendantOfView:row] || !SGRSavedControl(control)) {
            SGRObserveVisibilityForKey(control, &kStarVisibility, nil);
            [_controls removeObject:control];
            suppress(control, NO);
            continue;
        }
        BOOL saved = YES;
        for (UIView *part = control; part != row; part = part.superview) {
            if (part.hidden || part.alpha <= .01) { saved = NO; break; }
        }
        if ([control.accessibilityIdentifier hasPrefix:@"Components.UI.AddToButton"])
            saved = saved && [control isKindOfClass:UIControl.class] && [(UIControl *)control isSelected];
        saved = saved && SGRCanMoveSavedControl(control);
        suppress(control, saved);
        shown |= saved;
    }
    if (!shown) {
        [_star removeFromSuperview];
        return;
    }
    if (!_star) {
        _star = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"star.fill"]];
        _star.contentMode = UIViewContentModeScaleAspectFit;
        _star.userInteractionEnabled = NO;
        _star.isAccessibilityElement = NO;
        _star.accessibilityIdentifier = SGRPlainCheckIdentifier;
    }
    UIColor *accent = SGRAccent();
    if (![_star.tintColor isEqual:accent]) _star.tintColor = accent;
    BOOL rtl = row.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    CGFloat scale = row.traitCollection.displayScale ?: UIScreen.mainScreen.scale;
    CGFloat x = (rtl ? CGRectGetMaxX(row.bounds) - kStarCenter : CGRectGetMinX(row.bounds) + kStarCenter) - kStarSide / 2;
    CGFloat y = CGRectGetMidY(row.bounds) - kStarSide / 2;
    CGRect frame = CGRectMake(round(x * scale) / scale, round(y * scale) / scale, kStarSide, kStarSide);
    if (!CGRectEqualToRect(_star.frame, frame)) _star.frame = frame;
    if (_star.superview != row) [row addSubview:_star];
}
@end

void SGRForgetLeadingStar(UIView *cell, const void *key) {
    SGRStarRow *state = objc_getAssociatedObject(cell, key);
    if (!state) return;
    [state detach];
    objc_setAssociatedObject(cell, key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

BOOL SGRSetLeadingStar(UIView *cell, const void *key, UIView *row, BOOL liked) {
    SGRStarRow *state = objc_getAssociatedObject(cell, key);
    if (state && (!row || state.row != row)) {
        SGRForgetLeadingStar(cell, key);
        state = nil;
    }
    if (!row) return NO;
    if (!state) {
        state = [SGRStarRow new];
        state.controls = [NSHashTable weakObjectsHashTable];
        state.cell = cell;
        state.row = row;
        objc_setAssociatedObject(cell, key, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(row, &kStarOwner, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    state.liked = liked;
    SGForEachView(row, ^(UIView *v) {
        if (SGRSavedControl(v)) [state watch:v];
    });
    [state update];
    return state.star.superview != nil;
}

void SGRSavedControlChanged(UIView *control) {
    for (UIView *part = control.superview; part; part = part.superview) {
        SGRStarRow *state = objc_getAssociatedObject(part, &kStarOwner);
        if (!state) continue;
        [state watch:control];
        [state refresh];
        return;
    }
}
