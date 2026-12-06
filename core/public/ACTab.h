// Copyright 2026 The Argon Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

#ifndef ARGON_CORE_PUBLIC_ACTAB_H_
#define ARGON_CORE_PUBLIC_ACTAB_H_

#import <AppKit/AppKit.h>

#import "ACExport.h"

NS_ASSUME_NONNULL_BEGIN

@class ACPasswordOffer;
@class ACPermissionRequest;
@class ACProfile;
@class ACTab;

typedef NS_ENUM(NSInteger, ACTabOpenDisposition) {
  ACTabOpenDispositionForeground,
  ACTabOpenDispositionBackground,
  ACTabOpenDispositionPopup,
  ACTabOpenDispositionWindow,
} NS_SWIFT_NAME(TabOpenDisposition);

typedef NS_OPTIONS(NSUInteger, ACPermissionKinds) {
  ACPermissionKindCamera = 1 << 0,
  ACPermissionKindMicrophone = 1 << 1,
  ACPermissionKindLocation = 1 << 2,
  ACPermissionKindNotifications = 1 << 3,
  ACPermissionKindOther = 1 << 4,
} NS_SWIFT_NAME(PermissionKinds);

NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(TabDelegate)
@protocol ACTabDelegate <NSObject>
@optional
- (void)tabDidChangeTitle:(ACTab*)tab;
- (void)tabDidChangeURL:(ACTab*)tab;
- (void)tabDidChangeLoading:(ACTab*)tab;
- (void)tabDidChangeNavigationState:(ACTab*)tab;
- (void)tabDidChangeFavicon:(ACTab*)tab;
// The page opened a new tab or window (link with target, window.open,
// middle click). The receiver takes ownership by keeping `newTab`; if it does
// not, the new tab closes.
- (void)tab:(ACTab*)tab
    didRequestNewTab:(ACTab*)newTab
         disposition:(ACTabOpenDisposition)disposition;
// The page asked to close itself (window.close).
- (void)tabDidRequestClose:(ACTab*)tab;
// Something outside the tab asked to bring it forward, such as the picture in
// picture window's back to tab button.
- (void)tabDidRequestActivation:(ACTab*)tab;
- (void)tab:(ACTab*)tab didRequestFullscreen:(BOOL)fullscreen;
// Find-in-page results for the current search. `activeMatch` is 1-based and 0
// while the count is still being computed.
- (void)tab:(ACTab*)tab
    didUpdateFindMatches:(NSInteger)matches
             activeMatch:(NSInteger)activeMatch;
// Playback, audibility, mute or the media session's title or actions changed.
- (void)tabDidChangeMedia:(ACTab*)tab;
// A form submission produced a password worth saving or updating. Answer with
// one of the offer's methods. Without this method the offer appears as a sheet.
- (void)tab:(ACTab*)tab didOfferPassword:(ACPasswordOffer*)offer;
// The offer was replaced or its tab went away before it was answered.
- (void)tab:(ACTab*)tab didWithdrawPasswordOffer:(ACPasswordOffer*)offer;
// The page asked for permissions, such as the camera or location. Answer
// with one of the request's methods. Without this method the request appears
// as a sheet.
- (void)tab:(ACTab*)tab didRequestPermission:(ACPermissionRequest*)request;
// The request was decided elsewhere, or its tab was hidden, navigated or
// closed. A hidden tab asks again when it is shown.
- (void)tab:(ACTab*)tab
    didWithdrawPermissionRequest:(ACPermissionRequest*)request;
@end

AC_OBJC_EXPORT
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(PasswordOffer)
@interface ACPasswordOffer : NSObject

@property(readonly, copy) NSString* site;
@property(readonly, copy) NSString* username;
@property(readonly, getter=isUpdate) BOOL update;
// NO once answered or withdrawn; the answer methods then do nothing.
@property(readonly, getter=isPending) BOOL pending;

- (void)save;
- (void)notNow;
- (void)neverForThisSite;

- (instancetype)init NS_UNAVAILABLE;

@end

AC_OBJC_EXPORT
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(PermissionRequest)
@interface ACPermissionRequest : NSObject

// The requesting site, without the scheme for https.
@property(readonly, copy) NSString* site;
@property(readonly) ACPermissionKinds kinds;
// Chrome's wording for each request, such as "Use your MIDI devices".
@property(readonly, copy) NSArray<NSString*>* descriptions;
// The requested kinds macOS has turned off for Argon. Granting them would not
// help, so offer `openSystemSettings` instead.
@property(readonly) ACPermissionKinds blockedBySystem;
// NO once answered or withdrawn; the answer methods then do nothing.
@property(readonly, getter=isPending) BOOL pending;

- (void)allow;
- (void)allowThisTime;
- (void)block;
// Closes the request without deciding; the site may ask again.
- (void)notNow;
// Opens the macOS privacy pane for the first blocked kind and closes the
// request.
- (void)openSystemSettings;

- (instancetype)init NS_UNAVAILABLE;

@end

// One web page, backed by a WebContents in `profile`.
AC_OBJC_EXPORT
NS_SWIFT_UI_ACTOR
NS_SWIFT_NAME(Tab)
@interface ACTab : NSObject

@property(readonly) ACProfile* profile;
@property(weak, nullable) id<ACTabDelegate> delegate;

// The page's view. Add it to any view hierarchy; tabs from different
// profiles can share a window.
@property(readonly) NSView* view;

@property(readonly, copy, nullable) NSURL* url NS_SWIFT_NAME(url);
@property(readonly, copy) NSString* title;
@property(readonly, getter=isLoading) BOOL loading;
@property(readonly) double loadProgress;
@property(readonly) BOOL canGoBack;
@property(readonly) BOOL canGoForward;
@property(readonly, nullable) NSImage* favicon;

// Hidden tabs stop painting and are cheaper to keep around.
@property(getter=isVisible) BOOL visible;

// A frozen page stays in memory but runs no tasks. Only applies while the tab
// is hidden; showing the tab unfreezes it.
@property(getter=isFrozen) BOOL frozen;
// Drops the page and its renderer but keeps the tab, its URL and its back and
// forward history. Showing the tab reloads it.
- (void)discard;
@property(readonly, getter=isDiscarded) BOOL discarded;
// Capturing the camera, microphone, screen or a tab, or connected to a
// Bluetooth, USB, HID or serial device.
@property(readonly, getter=isCapturing) BOOL capturing;
// The page has had form input or edited content.
@property(readonly) BOOL hasUserEdits;

- (void)loadURL:(NSURL*)url NS_SWIFT_NAME(load(_:));
- (void)goBack;
- (void)goForward;
- (void)reload;
- (void)stop;
- (void)exitFullscreen;
- (void)focus;
- (void)close;
- (void)reloadBypassingCache;

// Opens or closes DevTools docked beside the page inside `view`.
- (void)toggleDevTools;
- (void)showDevToolsConsole;
// Starts DevTools' element picker.
- (void)inspectElement;

- (void)zoomIn;
- (void)zoomOut;
- (void)resetZoom;
// The page zoom as a percentage; 100 is the default size.
@property(readonly) NSInteger zoomPercent;

// A snapshot of the visible page at full resolution, delivered on the main
// thread. nil when the page has nothing to copy yet.
- (void)captureVisibleContentWithCompletion:
    (void (^)(NSImage* _Nullable image))completion
    NS_SWIFT_NAME(captureVisibleContent(completion:));

// The page's media session: set while it has controllable media, playing or
// paused.
@property(readonly) BOOL hasMedia;
@property(readonly, getter=isPlayingMedia) BOOL playingMedia;
@property(readonly, getter=isAudible) BOOL audible;
@property(getter=isMuted) BOOL muted;
// The media session's title, or empty when the page sets none.
@property(readonly, copy) NSString* mediaTitle;
@property(readonly) BOOL canPlayPreviousTrack;
@property(readonly) BOOL canPlayNextTrack;
@property(readonly) BOOL canEnterPictureInPicture;
@property(readonly, getter=isInPictureInPicture) BOOL inPictureInPicture;
- (void)playMedia;
- (void)pauseMedia;
- (void)previousTrack;
- (void)nextTrack;
- (void)togglePictureInPicture;
// Whether this site may go into picture in picture when you leave its tab.
// Stored as Chrome's per-site auto picture-in-picture setting; only an explicit
// block turns it off. Always NO for pages that are not http or https.
@property(nonatomic) BOOL autoPictureInPictureAllowed;
- (void)stopMedia;

// Chrome's print preview, shown over the page.
- (void)print;
- (void)printUsingSystemDialog;
// Save Page As, with the save panel.
- (void)savePage;

// Searches the page. Repeating the same text moves to the next or previous
// match. Results arrive through the delegate.
- (void)findText:(NSString*)text
         forward:(BOOL)forward
   caseSensitive:(BOOL)caseSensitive
    NS_SWIFT_NAME(find(_:forward:caseSensitive:));
// Ends the search. Keeps the active match selected unless `clearSelection`.
- (void)stopFindingClearingSelection:(BOOL)clearSelection
    NS_SWIFT_NAME(stopFinding(clearSelection:));
// The last text searched in this tab.
@property(readonly, copy) NSString* findText;

- (instancetype)init NS_UNAVAILABLE;

@end

NS_ASSUME_NONNULL_END

#endif  // ARGON_CORE_PUBLIC_ACTAB_H_
