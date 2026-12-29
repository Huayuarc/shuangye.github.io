#pragma once

#import <UIKit/UIKit.h>

// The signatures below are present in the iOS 17.0.3 runtime headers.
// Categories avoid linking to any private framework or class symbol.
@interface UIViewController (HuayuarcIslandBarFitHome)
- (BOOL)isIconContentHidden;
- (BOOL)isRotating;
@end

@interface UIWindow (HuayuarcIslandBarFitWindow)
- (BOOL)isContentHidden;
- (UIViewController *)homeScreenViewController;
- (id)statusBar;
@end

@interface UIWindowScene (HuayuarcIslandBarFitScene)
- (BOOL)isMainDisplayWindowScene;
- (id)lockScreenManager;
- (id)coverSheetPresentationManager;
- (id)controlCenterController;
- (id)switcherController;
- (id)layoutStateProvider;
@end

@interface NSObject (HuayuarcIslandBarFitSceneState)
- (BOOL)isUILocked;
- (BOOL)isVisible;
- (BOOL)isAnySwitcherVisible;
- (BOOL)isComplete;
- (BOOL)isInterrupted;
- (NSError *)error;
- (id)fromLayoutState;
- (id)toLayoutState;
- (BOOL)isDisplayExternal;
- (BOOL)isFullScreen;
- (BOOL)effectivelyRepresentsHomeScreen;
- (id)appLayout;
- (id)layoutState;
@end

@interface UIApplication (HuayuarcIslandBarFitApplication)
- (id)_accessibilityFrontMostApplication;
- (UIWindow *)statusBarWindowForEmbeddedDisplay;
@end

@interface UIView (HuayuarcIslandBarFitStatusBar)
- (id)statusBar;
@end
