#import "HAAppDelegate.hpp"
#import "HAMainController.hpp"
#import "HABootstrap.hpp"
#import "HADatabase.hpp"
#import "HAModels.hpp"
#import "HAModules.hpp"
#import "HAPaths.hpp"

#include <sys/sysctl.h>

@implementation HAAppDelegate {
    NSWindow *_window;
    NSWindow *_bootWindow;
    NSProgressIndicator *_bootBar;
    NSTextField *_bootLabel;
    HAMainController *_controller;
}

- (BOOL)isAppleSilicon {
    int value = 0;
    size_t size = sizeof(value);
    if (sysctlbyname("hw.optional.arm64", &value, &size, nullptr, 0) == 0) {
        return value == 1;
    }
    return NO;
}

- (void)buildMenu {
    NSMenu *menubar = [[NSMenu alloc] init];
    NSMenuItem *appItem = [[NSMenuItem alloc] init];
    [menubar addItem:appItem];
    NSMenu *appMenu = [[NSMenu alloc] init];
    [appMenu addItemWithTitle:@"О программе HealthAI" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [appMenu addItem:NSMenuItem.separatorItem];
    [appMenu addItemWithTitle:@"Завершить HealthAI" action:@selector(terminate:) keyEquivalent:@"q"];
    appItem.submenu = appMenu;

    NSMenuItem *editItem = [[NSMenuItem alloc] init];
    [menubar addItem:editItem];
    NSMenu *editMenu = [[NSMenu alloc] initWithTitle:@"Правка"];
    [editMenu addItemWithTitle:@"Вырезать" action:@selector(cut:) keyEquivalent:@"x"];
    [editMenu addItemWithTitle:@"Копировать" action:@selector(copy:) keyEquivalent:@"c"];
    [editMenu addItemWithTitle:@"Вставить" action:@selector(paste:) keyEquivalent:@"v"];
    [editMenu addItemWithTitle:@"Выбрать всё" action:@selector(selectAll:) keyEquivalent:@"a"];
    editItem.submenu = editMenu;

    NSMenuItem *helpItem = [[NSMenuItem alloc] init];
    [menubar addItem:helpItem];
    NSMenu *helpMenu = [[NSMenu alloc] initWithTitle:@"Справка"];
    NSMenuItem *updateItem = [helpMenu addItemWithTitle:@"Проверить обновления…"
                                                 action:@selector(checkUpdates:)
                                          keyEquivalent:@""];
    updateItem.target = _controller;
    helpItem.submenu = helpMenu;
    NSApp.mainMenu = menubar;
}

- (void)showBootWindow {
    _bootWindow = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 480, 156)
                                              styleMask:(NSWindowStyleMaskTitled)
                                                backing:NSBackingStoreBuffered
                                                  defer:NO];
    _bootWindow.title = @"HealthAI";
    NSView *content = _bootWindow.contentView;
    NSTextField *title = [NSTextField labelWithString:@"Подготовка HealthAI"];
    title.font = [NSFont systemFontOfSize:18 weight:NSFontWeightSemibold];
    title.frame = NSMakeRect(24, 108, 432, 24);
    _bootLabel = [NSTextField labelWithString:@"Проверяю файлы приложения..."];
    _bootLabel.font = [NSFont systemFontOfSize:13];
    _bootLabel.textColor = NSColor.secondaryLabelColor;
    _bootLabel.frame = NSMakeRect(24, 78, 432, 22);
    _bootBar = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(24, 42, 432, 16)];
    _bootBar.minValue = 0;
    _bootBar.maxValue = 100;
    _bootBar.indeterminate = NO;
    [content addSubview:title];
    [content addSubview:_bootLabel];
    [content addSubview:_bootBar];
    [_bootWindow center];
    [_bootWindow makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
}

- (void)openMainWindow {
    _controller = [[HAMainController alloc] init];
    NSRect frame = NSMakeRect(0, 0, 1180, 760);
    _window = [[NSWindow alloc] initWithContentRect:frame
                                          styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                     NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
    _window.title = @"HealthAI";
    _window.minSize = NSMakeSize(1100, 700);
    _window.restorable = NO;
    [_window setFrame:NSMakeRect(80, 80, 1180, 760) display:YES];
    _window.contentViewController = _controller;
    _window.titlebarAppearsTransparent = NO;
    [_window center];
    _window.collectionBehavior = NSWindowCollectionBehaviorMoveToActiveSpace;
    [self buildMenu];
    [_bootWindow orderOut:nil];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    HAScheduleNotifications();
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    if (![self isAppleSilicon]) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"Нужен Mac с процессором M";
        alert.informativeText = @"Эта версия HealthAI собрана только для Apple Silicon.";
        [alert runModal];
        [NSApp terminate:nil];
        return;
    }

    [self showBootWindow];
    BOOL skipModels = [NSProcessInfo.processInfo.environment[@"HEALTHAI_SKIP_MODEL_BOOTSTRAP"] isEqualToString:@"1"];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *bootError = nil;
        BOOL ok = skipModels ? HAPrepareLocalFiles(^(NSInteger percent, NSString *message) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_bootBar.doubleValue = percent;
                self->_bootLabel.stringValue = message ?: @"";
            });
        }, &bootError)
                             : HAPrepareWorkspace(^(NSInteger percent, NSString *message) {
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_bootBar.doubleValue = percent;
                self->_bootLabel.stringValue = message ?: @"";
            });
        }, &bootError);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!ok) {
                NSAlert *alert = [[NSAlert alloc] init];
                NSString *text = bootError.localizedDescription ?: @"";
                BOOL corrupt = [text containsString:@"повреждена"] || [text containsString:@"таблиц"];
                alert.messageText = corrupt ? @"База данных повреждена" : @"Подготовка не завершена";
                alert.informativeText = text.length > 0 ? text : (HAVerifyModels()[@"message"] ?: @"");
                if (corrupt) {
                    [alert addButtonWithTitle:@"Закрыть"];
                    [alert runModal];
                    [NSApp terminate:nil];
                    return;
                }
                [alert addButtonWithTitle:@"Продолжить"];
                [alert runModal];
            }
            [self openMainWindow];
        });
    });
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return YES;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    HAStopModels();
    HACloseDatabase();
}

@end
