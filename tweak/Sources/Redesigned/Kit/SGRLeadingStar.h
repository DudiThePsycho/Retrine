#import "SGRRefinements.h"

BOOL SGRSetLeadingStar(UIView *cell, const void *key, UIView *row, BOOL liked);
void SGRForgetLeadingStar(UIView *cell, const void *key);
BOOL SGRLeadingStarSuppresses(UIView *control);
BOOL SGRLeadingStarFits(UIView *row, UIView *rank);
BOOL SGRSavedControl(UIView *view);

BOOL SGRCanMoveSavedControl(UIView *control);
void SGRSavedControlChanged(UIView *control);
