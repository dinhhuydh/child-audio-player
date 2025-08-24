#import "SceneDelegate.h"
#import "ViewController.h"

@implementation SceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) { return; }
    UIWindowScene *windowScene = (UIWindowScene *)scene;
    self.window = [[UIWindow alloc] initWithWindowScene:windowScene];
    ViewController *root = [[ViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:root];
    self.window.rootViewController = nav;
    [self.window makeKeyAndVisible];
}

// Persist playback state when app goes inactive/background
- (void)sceneWillResignActive:(UIScene *)scene {
    UINavigationController *nav = (UINavigationController *)self.window.rootViewController;
    if ([nav.topViewController isKindOfClass:[ViewController class]]) {
        ViewController *vc = (ViewController *)nav.topViewController;
        if ([vc respondsToSelector:@selector(savePlaybackState)]) {
            [vc performSelector:@selector(savePlaybackState)];
        }
    }
}

@end
