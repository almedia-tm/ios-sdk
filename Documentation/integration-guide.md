# Almedia SDK for iOS - Integration Guide

This guide walks through integrating the Almedia SDK into an iOS app, from installing the package to a working linking flow, reward notifications and player events. It covers when each callback fires and in what order, and what to do when something goes wrong. The [README](../README.md) is the quick start. The [Reference](#reference) at the end collects the rules in one place, and Xcode's Quick Help (Option-click) documents every symbol.

---

## Contents

1. [Overview](#overview) — what the SDK does, and which screens it owns.
2. [Threading](#threading) — the API is `@MainActor`, and every delegate call arrives on the main thread.
3. [Requirements](#requirements) — deployment target, the iOS version the SDK activates on, and Xcode.
4. [Get your integration key](#get-your-integration-key) — who issues it, and what it is not.
5. [Install the package](#install-the-package) — adding the Swift package in Xcode or in `Package.swift`.
6. [Initialize the SDK](#initialize-the-sdk) — the one call at launch, and every field of `AlmediaConfig`.
7. [Listen to SDK events](#listen-to-sdk-events) — the three `AlmediaDelegate` methods you must implement.
8. [Disabled features](#disabled-features) — hiding part of the Freecash experience from some or all players.
9. [Status and lifecycle](#status-and-lifecycle) — the state machine, and which flag gates which screen.
10. [Show the link entry point](#show-the-link-entry-point) — your own button, or the Link button the SDK draws.
11. [The linking flow](#the-linking-flow) — where the player goes to link, and what fires when they come back.
12. [Reward hub](#reward-hub) — the screen showing what the player has earned and what comes next.
13. [Offers](#offers) — an extra way to earn, in its own screen, available only some of the time.
14. [Boosts](#boosts) — rewarding the player on Freecash for something they did in your app.
15. [Pausing your app](#pausing-your-app) — every SDK screen covers your app; pause gameplay, audio and video around it.
16. [Reward notifications](#reward-notifications) — fetching reward notifications, delivering them, and acting on one.
17. [In-game reward grants](#in-game-reward-grants) — crediting rewards the backend asks for, exactly once.
18. [Progress and rewards](#progress-and-rewards) — the snapshot of what a linked player has earned so far.
19. [Player events](#player-events) — reporting what the player did, so the backend can attribute it to the install.
20. [App Tracking Transparency](#app-tracking-transparency) — what to add if your app asks for tracking permission.
21. [App Store privacy labels](#app-store-privacy-labels) — what to declare under App Privacy.
22. [Logging](#logging) — passing a logger, and what the SDK writes.
23. [Error handling](#error-handling) — which failures reach you, and why none of them is fatal.
24. [Crash symbolication](#crash-symbolication) — why SDK frames symbolicate with no extra step.
25. [Compatibility and upgrades](#compatibility-and-upgrades) — pinning a version, and why every `switch` needs `@unknown default`.
26. [Test your integration](#test-your-integration) — pointing a development build at the testing backend.
27. [Troubleshooting](#troubleshooting) — symptoms, and what to check for each.
28. [Reference](#reference) — every member, callback order, limit and error in one place.

---

## Overview

The SDK connects your app to Freecash. A player who links a Freecash account earns rewards for playing. A player who came to your app from Freecash sees their balance, progress and reward notifications without the linking step.

| The SDK does | Your app does |
|---|---|
| Linking, in its own web view, in the default browser or in the Freecash app, as the backend decides | Decides where the entry points go and shows them while the status allows |
| The reward hub, offers and boosts, in its own screens | Draws the Link button from the state the SDK gives |
| Fetches notifications, reward grants and progress | Shows notifications and progress, and credits in-game rewards |
| Validates, batches and delivers player events | Reports player events with `track(_:)` |

The backend decides what each player can open, and every `AlmediaStatus` says so. Outside its own screens, the SDK has no UI.

---

## Threading

The whole API is `@MainActor`. Call the SDK from the main thread, and expect every delegate callback on the main thread. In the Swift 6 language mode, the compiler checks this for you.

- Every call returns at once. The SDK queues the work and runs calls in the order your app made them. Calls made after `initialize` wait for it to finish.
- A delegate callback can call the SDK. The call is queued and runs after the callback returns.
- Callbacks of other SDKs, such as an ad network's, can run on a background thread. Move to the main actor before you call the SDK from one:

```swift
Task { @MainActor in
    Almedia.shared.track(.adImpression(network: network, revenue: revenue, currency: "USD"))
}
```

The logger is the one exception: the SDK can call it from any thread, see [Logging](#logging).

---

## Requirements

| Item | Minimum | Tested on |
|---|---|---|
| iOS deployment target | 13.0 | |
| iOS the SDK runs on | 16.0 | 16.x, 17.x, 18.x, 26.x |
| Xcode | 16 | 26.2 |

- An app that targets iOS 13 to 15 builds and launches with the SDK. Below iOS 16 the SDK stays inactive, see [Status and lifecycle](#status-and-lifecycle).
- The API is Swift only. The Swift 6 language mode is supported.
- An integration key, see [Get your integration key](#get-your-integration-key).
- `NSUserTrackingUsageDescription` in your `Info.plist`, only if your app asks for tracking permission.

---

## Get your integration key

Your Almedia integration manager issues the integration key for your iOS app. It is not a cryptographic secret, but keep it out of public repositories.

Development builds use the same key, on the testing backend, see [Test your integration](#test-your-integration).

---

## Install the package

In Xcode, choose **File > Add Package Dependencies...**, enter `https://github.com/almedia-tm/ios-sdk`, pick the **Exact Version** `2.0.0` and add the `AlmediaSDK` library to your app target.

In a `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/almedia-tm/ios-sdk", exact: "2.0.0")
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [.product(name: "AlmediaSDK", package: "ios-sdk")]
    )
]
```

- Xcode embeds the framework with its privacy manifest, and adds the SDK's dSYM to your archives.
- To check the install, build a file with `import AlmediaSDK` and Option-click `Almedia`: Quick Help shows its documentation.
- Pin an exact version, see [Compatibility and upgrades](#compatibility-and-upgrades).

---

## Initialize the SDK

Call `initialize(config:logger:)` once, early at launch.

```swift
import AlmediaSDK
import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        Almedia.shared.initialize(config: AlmediaConfig(integrationKey: "YOUR_INTEGRATION_KEY"))
        return true
    }
}
```

In a SwiftUI app, make the same call from your `App`'s `init()`.

- The call returns at once. The SDK fetches its configuration and the player's status in the background, and reports the result through `almedia(_:didChangeStatus:)`.
- Register delegates before `initialize`, and make every other call after it. A call made before `initialize` is not kept: `track(_:)`, the global event params and `startLinking(placement:)` report `invalidState`, and the `show` methods only log. Only the polling switches are stored, see [Polling](#polling).
- `initialize` finishes once the configuration is in, and the status follows. A call that opens a screen needs the status, so make it from the first `almedia(_:didChangeStatus:)` on.
- If your app asks for tracking permission, ask before `initialize`, see [App Tracking Transparency](#app-tracking-transparency).

### Configuration

Everything except the integration key is optional.

```swift
let config = AlmediaConfig(
    integrationKey: "YOUR_INTEGRATION_KEY",
    appsFlyerID: appsFlyerUID,
    accountID: player.id,
    trafficSource: mediaSource
)
Almedia.shared.initialize(config: config)
```

| Parameter | Default | What it is |
|---|---|---|
| `integrationKey` | - | Your integration key. A blank key fails `initialize` with `invalidConfiguration`. |
| `idfa`, `idfv` | `nil` | Only if your app already reads them. The SDK gathers both itself, and a value you pass wins. The IDFA is sent only while the player allows tracking. |
| `adjustDeviceID`, `appsFlyerID`, `tenjinAnalyticsInstallationID` | `nil` | Your attribution SDK's device ID, which improves attribution. |
| `accountID` | `nil` | The player's ID in your app. Opaque to the SDK: keep its format stable, so the same player is recognized across sessions. |
| `notificationsPollingInterval` | `30` | Seconds between notification polls, used only while the backend sets no interval. At least 5, rounded up to whole seconds, at most an hour. |
| `trafficSource` | `nil` | Where the player was acquired: your attribution SDK's media source as is, such as `applovin_int`. Sent only on the linking link. |
| `meta1` to `meta4` | `nil` | Your own values for server-to-server reporting, sent only on the linking link. |
| `disabledFeatures` | `[]` | Features your app hides, see [Disabled features](#disabled-features). |
| `backend` | `.production` | Leave it in store builds, see [Test your integration](#test-your-integration). |

`trafficSource` and each `meta` value hold up to 250 UTF-8 bytes. A longer value is left off the link, with a warning in the log.

### Calling initialize again

- **The same config** changes nothing. Before the first status arrives, it asks for the status again, so it can retry a failed start.
- **A different config**, such as another `accountID` after the player switches accounts, ends the session and starts a new one. An SDK screen that is still open closes, with its `almedia(_:didDismiss:result:)`. The status returns to `.notInitialized`, which `almedia(_:didChangeStatus:)` reports, and then resolves again. A progress snapshot belonged to the old session, so `almedia(_:didUpdateProgress:)` fires with `nil`.
- **An invalid config** reports `invalidConfiguration` and changes nothing else: a running session keeps going.
- **The logger** of the latest call is the one the SDK uses, and `nil` silences it.

---

## Listen to SDK events

The SDK reports everything through `AlmediaDelegate`. Three methods are required: `almedia(_:didChangeStatus:)`, `almedia(_:didFailLinkingWith:)` and `almedia(_:didFailWith:)`. The others have empty default implementations.

```swift
@MainActor
final class AlmediaModel: ObservableObject, AlmediaDelegate {
    @Published private(set) var status: AlmediaStatus
    @Published private(set) var progress: AlmediaProgress?

    init() {
        status = Almedia.shared.status
        progress = Almedia.shared.progress
        Almedia.shared.addDelegate(self)
    }

    func almedia(_ almedia: Almedia, didChangeStatus status: AlmediaStatus) {
        self.status = status
    }

    func almedia(_ almedia: Almedia, didUpdateProgress progress: AlmediaProgress?) {
        self.progress = progress
    }

    func almedia(_ almedia: Almedia, didFailLinkingWith error: AlmediaError) {
        print("Almedia linking failed: \(error.localizedDescription)")
    }

    func almedia(_ almedia: Almedia, didFailWith error: AlmediaError) {
        print("Almedia error: \(error.localizedDescription)")
    }
}
```

- **Several listeners.** Each object calls `addDelegate(_:)`. The `delegate` property is one more slot: assigning it replaces the previous object. Events reach `delegate` first, then the added delegates in the order they were added. Adding an object twice still delivers each event once.
- **Weak references.** The SDK holds every delegate weakly. Keep yours alive, for example as a `@StateObject` of your `App` or a property of a long-lived service. A delegate that is deallocated stops receiving events, with no error.
- **Catching up.** An object that registers after launch reads `status`, `progress` and `buttonState` first, as `AlmediaModel` does. Each property is current before its callback fires.
- `removeDelegate(_:)` undoes `addDelegate(_:)` only. To clear the `delegate` slot, set it to `nil`.

---

## Disabled features

If your app hides part of the Freecash experience from some or all of its players, such as an A/B test of the entry point, a staged rollout of the reward hub or offers in one region only, declare it. To Almedia, an undeclared rollout looks like a broken integration: players who saw nothing and did not convert. Declaring it makes the backend do the hiding for you, so no entry point leads to a screen that will not open.

```swift
let config = AlmediaConfig(
    integrationKey: "YOUR_INTEGRATION_KEY",
    disabledFeatures: [.offer, .notifications]
)
```

| Feature | What the player does not get |
|---|---|
| `.linking` | The link entry point: `link` reads `.notAvailable` with reason `.disabled`. A player who is already linked is unaffected. |
| `.rewardHub` | The reward hub: `canShowRewardHub` is false. |
| `.offer` | Offers: `canShowOffer` is false. |
| `.notifications` | Notifications. Grants, progress and button notifications still arrive. |
| `.messages` | Everything the SDK fetches: notifications, grants, progress, task completions, balance changes and button notifications. No polling, and `fetchNotifications()` reports `invalidState`. |
| `.linkButton` | The Link button: `buttonState` stays `nil` and button notifications are dropped. |

The set is declared at initialization only. There is no runtime call: to change it, initialize with a new config, which starts a new session.

---

## Status and lifecycle

After `initialize`, the status moves through a small state machine. `Almedia.shared.status` holds the current status, and `almedia(_:didChangeStatus:)` fires on every change.

```
notInitialized
      │  initialize(config:logger:)
      ▼
  ┌── eligible ────── the player can link
  ├── linked ──────── linked at launch, or just now
  ├── notAvailable ── linking is not offered to this player
  ├── blocked ─────── the backend blocked the player
  └── disabled ────── the SDK is off for this app
```

The status holds where the player stands with Link, in `link`, and which SDK screens can open right now, in four flags: `canShowLink`, `canShowRewardHub`, `canShowOffer` and `canShowBoost`. Drive your entry points from the flags, and test `link` only when you need the Link state itself:

```swift
func almedia(_ almedia: Almedia, didChangeStatus status: AlmediaStatus) {
    render(status)
}

private func render(_ status: AlmediaStatus) {
    linkButton.isHidden = !status.canShowLink
    rewardHubButton.isHidden = !status.canShowRewardHub
    offerButton.isHidden = !status.canShowOffer
    boostButton.isHidden = !status.canShowBoost
}
```

| `link` | Meaning |
|---|---|
| `.notInitialized` | Before the first status. |
| `.disabled` | The SDK is off for this app: the integration killswitch is on, or the configuration could not be fetched at launch. The SDK tries again on the next launch. |
| `.eligible` | The player can link. |
| `.linked(linkedAt:)` | The player has linked. `linkedAt` is `nil` if the backend's timestamp did not parse. |
| `.notAvailable(reason:rawReason:isRetryable:)` | Linking is not available for this player, see [Why linking is not available](#why-linking-is-not-available). |
| `.blocked(reason:rawReason:isRetryable:)` | The player is blocked: `.banned`, `.revoked` or `.unknown`. |

- The SDK refreshes the status after `initialize`, when your app returns to the foreground, after its screens close and when the player comes back from linking outside your app. Only a change fires the callback, and `status` already holds the new value when it fires.
- A `switch` over `link`, or any other SDK enum, needs `@unknown default`, see [Enums that can grow](#enums-that-can-grow).
- Below iOS 16 `link` becomes `.notAvailable` with reason `.unknown`, `almedia(_:didFailWith:)` reports `invalidState`, and every later call does nothing. Pass a logger to see why.

### Why linking is not available

`.notAvailable` covers several backend decisions, and `reason` tells you which one. `.holdout`: an experiment holds a share of players out of linking, to measure its effect. `.disabled`: your app declared `.linking` in its [disabled features](#disabled-features), or linking is off for your integration. `.unknown`: anything else, including reasons this SDK version does not know. `.blocked` has its own reasons: `.banned`, `.revoked` and `.unknown`.

**The reason does not change what your UI does.** Hide the link entry point whatever the reason. Use the reason for analytics and support. `rawReason` is what the backend sent, and `isRetryable` says whether the SDK checks again on its own: there is nothing for your app to retry.

### What can be shown

`link` does not tell you whether a screen will open. The backend decides that per entry point: a linked player can have no reward hub, a player who is not linked can have one, and an offer can appear or disappear during a session. The four flags answer it on every status. A change to a flag alone is a status change, so `almedia(_:didChangeStatus:)` keeps every entry point current. The flags do not promise that a screen loads or that linking succeeds.

---

## Show the link entry point

Players link from an entry point in your app: a button of your own, or the Link button, whose look the backend decides.

### Your own entry point

Show it while `status.canShowLink` is true, and call `startLinking(placement:)` when the player taps it.

```swift
@objc private func linkTapped() {
    Almedia.shared.startLinking(placement: .banner)
}
```

`placement` tells the backend which surface the player tapped. It does not change the flow.

| Placement | The player tapped |
|---|---|
| `.popup` | A dialog in your app |
| `.banner` | A banner in your app |
| `.rewardHub` | Your rewards or store screen |
| `.notification` | A notification. The SDK passes it itself when a notification's action starts linking. |

- When linking cannot start, an eligible player gets `almedia(_:didFailLinkingWith:)`. Any other status gets `almedia(_:didFailWith:)` with `invalidState`, or `disabled` while the SDK is off.
- A second tap does nothing while the linking web view is open, or within a second of handing the link to the browser or the Freecash app.

### The Link button

If your app has a Link button, the backend decides what it shows and what a tap opens, and your app draws it. `Almedia.shared.buttonState` holds the current state, or `nil` to hide the button. `almedia(_:didChangeButtonState:)` fires on every change, with `buttonState` already updated.

```swift
func almedia(_ almedia: Almedia, didChangeButtonState state: AlmediaButtonState?) {
    render(state)
}

private func render(_ state: AlmediaButtonState?) {
    guard let state else {
        linkButton.isHidden = true
        return
    }
    linkButton.isHidden = false
    badgeLabel.text = state.badge
    cornerIcon.image = state.indicator.flatMap { UIImage(named: "almedia-\($0.rawValue)") }
}

@objc private func linkButtonTapped() {
    Almedia.shared.performButtonAction()
}
```

| Property | What to show |
|---|---|
| `indicator` | An icon in the corner: `.lock`, `.check` or `.pending`. Leave the corner empty for `nil` or a name your app has no image for. |
| `badge` | A text badge, or none. |
| `countdown` | A countdown to `endsAt`, or none. Reaching zero changes nothing until the next state arrives. |
| `progress` | Progress toward a goal, or none. Show the ratio of `value` to `target`, not the numbers. |
| `action` | What a tap opens, or `nil` for the default: linking while the player can link, else the reward hub. Pass every tap to `performButtonAction()` either way. |

Render the state as given rather than deriving it from the status: the backend decides it per Link status. If your app has no Link button, add `.linkButton` to `disabledFeatures`.

#### Button notifications

Button notifications are messages to show with the Link button. `almedia(_:didReceiveButtonNotifications:)` delivers them in server order.

- `display` is `.bubble`, next to the button, or `.banner`, at the top of the screen. `nil` or a value your app does not know means a bubble.
- `icon` names a bundled icon, such as `.link` or `.coin`. `nil` or a name your app has no image for means your default icon.
- `headline` is the first line. `bodyTemplate` is the optional second line, where `{reward}` stands for `reward` and `{inGameReward}` for `inGameReward`. Render a placeholder without its value, or one your app does not know, as nothing.
- `effect` names a one-off animation, such as `.coins`, or `nil` for none.
- Pass a tap to `performAction(for:)`. Without an `action`, it opens the Link button's default: linking while the player can link, else the reward hub.
- A message can arrive twice: deduplicate on `id`.

---

## The linking flow

The backend picks the route: the SDK's own web view, the Freecash app when it is installed (with the web view as the fallback), or the player's default browser, such as Safari or Chrome. On the browser route, iOS can open the link in the Freecash app instead, when the app is installed.

| Route | What your app gets |
|---|---|
| Web view | `almedia(_:didPresent:)` and `almedia(_:didDismiss:result:)` with `.linking`. After the dismissal: `almedia(_:didChangeStatus:)` if the status changed, then `almedia(_:didCompleteLinkingAt:)` if the player linked. Without a link, `almediaDidCancelLinking(_:)` follows when the player closed the screen, and `almedia(_:didFailLinkingWith:)` when it failed to load. |
| Freecash app or browser | Your app goes to the background. When the player comes back, the SDK checks the status: a new link brings `almedia(_:didChangeStatus:)` and `almedia(_:didCompleteLinkingAt:)`. Coming back without linking brings no cancel callback. |

The SDK needs no `LSApplicationQueriesSchemes` entry in your `Info.plist`.

### `almedia(_:didCompleteLinkingAt:)`

It fires only when the player links during the current session. A player who was already linked at launch gets `.linked` through `almedia(_:didChangeStatus:)` instead. Use it for what should happen on the link itself, such as a celebration or a one-time analytics event:

```swift
func almedia(_ almedia: Almedia, didCompleteLinkingAt linkedAt: Date?) {
    showThanksForLinking()
}
```

- After the web view, it comes after `almedia(_:didDismiss:result:)`, so your app has already resumed when you show the celebration.
- To know whether the player is linked right now, read `status.link` in `almedia(_:didChangeStatus:)`. That covers fresh links and players linked at launch alike.
- When linking in the web view fails or the player closes it, `almedia(_:didFailLinkingWith:)` or `almediaDidCancelLinking(_:)` fires, and the player can try again.

---

## Reward hub

The reward hub shows the player what they have earned and what comes next. Open it while `status.canShowRewardHub` is true:

```swift
Almedia.shared.showRewardHub()
```

- Show the entry point from `canShowRewardHub`, see [What can be shown](#what-can-be-shown). Availability does not follow `link`, and it can change during a session.
- A call while the flag is false only logs the reason, and no callback fires.
- One SDK screen shows at a time. A call while another is open only logs.

### Screen lifecycle

The reward hub reports `.rewardHub` through `almedia(_:didPresent:)` and `almedia(_:didDismiss:result:)`, see [Pausing your app](#pausing-your-app). The result says how the screen closed:

```swift
func almedia(_ almedia: Almedia, didDismiss screen: AlmediaScreen, result: AlmediaInAppScreenResult) {
    guard screen == .rewardHub else { return }
    switch result {
    case .completed, .cancelled:
        break
    case .failed(let reason):
        print("The reward hub did not load: \(reason)")
    @unknown default:
        break
    }
}
```

---

## Offers

An offer gives the player another way to earn, in its own screen. Open it while `status.canShowOffer` is true:

```swift
Almedia.shared.showOffer()
```

The offer page can show the App Store sheet of the offered app over your app.

### Availability comes and goes

The player has an offer only some of the time: an offer available at launch can be gone an hour later, and one that was absent can appear. Do not keep a "this player has an offer" flag of your own, since it goes stale. Show the entry point from the status instead:

```swift
func almedia(_ almedia: Almedia, didChangeStatus status: AlmediaStatus) {
    offerButton.isHidden = !status.canShowOffer
}
```

A tap that lands after the offer went away does nothing but log.

### Offer lifecycle

The offer screen reports `.offer` through `almedia(_:didPresent:)` and `almedia(_:didDismiss:result:)`, with the same results as the reward hub. One SDK screen shows at a time.

---

## Boosts

A boost rewards the player on Freecash for something they completed in your app, such as watching a rewarded ad. The backend decides who can get one, and that includes players who have not linked. When the player has finished, open the boost screen with what they completed:

```swift
func rewardedAdDidClose(network: String, revenue: Double) {
    guard Almedia.shared.status.canShowBoost else { return }
    Almedia.shared.showBoost(network: network, revenue: revenue, currency: "USD", reward: "50 gems")
}
```

Call it once the ad has closed, not from the ad's reward callback, or the screen can open behind the ad. The page grants the boost and shows the result.

### What to send

| Parameter | Required | What to pass |
|---|---|---|
| `network` | Yes | The ad network that served the impression, such as `"applovin"`. |
| `revenue` | Yes | What the impression earned you, in `currency`. A negative value, such as AppLovin MAX's `-1` for an unknown amount, is sent as is. |
| `currency` | No | The currency of `revenue`, sent as is. Defaults to `"USD"`. |
| `reward` | No | What the player got in your app, such as `"50 gems"`. |

When the boost could open, a blank `network` or `currency`, or a `revenue` that is not finite, reports `invalidState` and opens nothing.

### Show the entry point only while a boost is available

Show a boost placement from `canShowBoost`, as for offers. A call while the flag is false, or while another SDK screen is open, only logs the reason.

### Boost lifecycle

The boost screen reports `.boost` through `almedia(_:didPresent:)` and `almedia(_:didDismiss:result:)`, with the same results as the other screens. The SDK does not stop a second call for the same ad: whether the page grants a second boost is up to the backend.

---

## Pausing your app

Every SDK screen covers your app while it is open: the linking web view, the reward hub, offers, the boost screen and a notification's page. `almedia(_:didPresent:)` and `almedia(_:didDismiss:result:)` tell you when to pause what should not run behind the page, such as gameplay, audio or video, and when to resume it:

```swift
func almedia(_ almedia: Almedia, didPresent screen: AlmediaScreen) {
    pause()
}

func almedia(_ almedia: Almedia, didDismiss screen: AlmediaScreen, result: AlmediaInAppScreenResult) {
    resume()
}
```

What makes it safe to wire them straight to pause and resume:

- **Matched pairs.** A screen that appears fires exactly one `didPresent` and, later, exactly one `didDismiss`.
- **No-ops fire nothing.** A call that opens nothing fires neither, so your app never pauses for a screen that never appeared.
- **`didPresent` fires early.** It fires once the SDK commits to the screen, before the page loads.
- **`didDismiss` fires first.** It fires as soon as the screen is gone, and opening another SDK screen from it works. The status refresh that follows lands after it: read the new status in `almedia(_:didChangeStatus:)`, because in `didDismiss` the `status` property still holds the value from before the screen closed.
- **Linking outside your app is excluded.** When linking runs in the browser or the Freecash app, your app goes to the background instead. Handle it with your app's usual lifecycle.
- **Browser actions are excluded.** A notification's `.openBrowser(url:)` action also sends your app to the background, and fires neither.

`screen` says which screen it was, for analytics or per-screen behavior. `result` is `.completed` when the page closed itself, `.cancelled` when the player closed it, and `.failed(reason)` when it could not load.

---

## Reward notifications

The SDK fetches reward notifications and delivers them through `almedia(_:didReceiveNotifications:)`. It has no UI for them: your app shows them, and passes a tap to `performAction(for:)`.

```swift
func almedia(_ almedia: Almedia, didReceiveNotifications notifications: [AlmediaNotification]) {
    for notification in notifications where shownIDs.insert(notification.id).inserted {
        if notification.display == .tray {
            inbox.append(notification)
        } else {
            showToast(notification)
        }
    }
}

func notificationTapped(_ notification: AlmediaNotification) {
    Almedia.shared.performAction(for: notification)
}
```

| Property | What it is |
|---|---|
| `id` | Unique per notification. A notification can arrive twice: deduplicate on it. |
| `timestamp` | When the backend created it, or `nil` if its timestamp did not parse. |
| `title`, `body` | The text to show. |
| `iconURL` | An icon to show, or `nil`. |
| `display` | `.popup` for a toast or dialog, `.tray` for a list. A value this SDK does not know arrives as `.popup`. |
| `action` | What a tap does, or `nil` for an informational notification. |

### Actions

`performAction(for:)` runs the notification's action:

| Action | What happens |
|---|---|
| `.openWebview(url:)` | Opens the page in an SDK screen, with `didPresent` and `didDismiss` for `.notification`. |
| `.openBrowser(url:)` | Hands the URL to the system: the default browser, the app that claims the link, or a mail or SMS composer. No screen callbacks. |
| `.showRewardHub`, `.showOffer` | Opens the screen as `showRewardHub()` and `showOffer()` do, with the same flags and callbacks. |
| `.showLink` | Starts linking as `startLinking(placement: .notification)` does, while the player is eligible and can link. |

- The two page actions work in every status but `.disabled`: the backend decides who gets them.
- A tap that cannot act only logs: no action, a screen whose flag is false, another SDK screen open, or a second tap within a second of opening the browser.

### Polling

- Polling is on by default. The SDK polls only while the backend asks for it, which it decides per player, and only while your app is in the foreground.
- The interval comes from the backend, or from `notificationsPollingInterval` while the backend sets none.
- `stopNotificationPolling()` stops polling for this player. The choice is stored: it holds across launches and SDK updates until `startNotificationPolling()`.
- `startNotificationPolling()` cannot start polling the backend has not asked for, or that `disabledFeatures` turns off.

### Manual fetch

`fetchNotifications()` fetches once, now, for a pull to refresh or right after a reward.

- It works with polling stopped, and restarts the timer while polling runs.
- It needs the backend to deliver messages to this player, and reports `invalidState` otherwise.
- The backend can hold a fetch for up to a minute, until a message arrives. A fetch that brings no notification fires nothing, so clear a "new" badge when you start the fetch, not in the callback.

---

## In-game reward grants

The backend can ask your app to credit in-game rewards. The SDK credits nothing itself: crediting, and any animation or sound with it, is your app's job.

```swift
func almedia(_ almedia: Almedia, didRequestInGameRewardGrant grant: AlmediaInGameRewardGrant) {
    guard !grantedIDs.contains(grant.id) else { return }
    for reward in grant.rewards {
        inventory.add(reward.amount, of: reward.code)
    }
    grantedIDs.insert(grant.id)
    save() // the granted IDs together with the inventory
}
```

There is nothing extra to start. Grants travel with notifications, so `fetchNotifications()` fetches them and `stopNotificationPolling()` suspends them. Implementing this method lets Almedia see that grants reach your app.

### One event per grant

A grant is one bundle: "250 gems and 3 spins for finishing the chapter" arrives as one call, with one `id` and two items in `rewards`. Show one celebration for it.

`amount` is a `Double` and can carry fractions, so do not truncate it. `code` is the reward code agreed with Almedia, such as `"gems"`. Treat a code your app does not know as nothing to credit rather than an error.

### Delivery is at-least-once

The same grant can arrive more than once, for example after a crash. Deduplicate on `id`, and store the IDs you granted together with what you credited. The server-to-server reward postback stays the authoritative record of what was granted: reconcile against it if your economy needs certainty.

---

## Progress and rewards

A linked player earns coins on Freecash for tasks in your app. The SDK keeps the latest view of that progress, and tells you when the backend reports a completed task or a balance change. There is nothing to start: progress travels with notifications.

### The snapshot

`Almedia.shared.progress` holds the latest snapshot, or `nil` when there is none. `almedia(_:didUpdateProgress:)` fires for each newer snapshot, with `progress` already updated, and with `nil` when the snapshot is dropped:

```swift
func almedia(_ almedia: Almedia, didUpdateProgress progress: AlmediaProgress?) {
    guard let progress else {
        progressPanel.isHidden = true
        return
    }
    progressPanel.isHidden = false
    balanceLabel.text = format(progress.balance.inPlayerCurrency)
    render(tasks: progress.pending)
}
```

- A snapshot replaces the previous one whole.
- `nil` means the snapshot was dropped: the SDK was initialized again, or the player's account changed.
- Progress lives in memory only, so it is `nil` at every launch until the first snapshot arrives.

| Property | What it is |
|---|---|
| `username` | The player's Freecash username, or `nil`. |
| `balance` | The player's total Freecash balance. |
| `earned` | What the player has earned in your app, lifetime. |
| `pending` | Tasks still to do. |
| `completed` | Completions, newest first. The same task can be completed more than once. |
| `expired` | Tasks that can no longer be achieved. |

Each `AlmediaTask` has a `title`, the `reward` one completion pays and an optional `progress`, a `value` toward a `target`. `kind` groups similar tasks, such as `.daily` or `.timeLimited`. The set is open: show a kind your app does not know as `.main`.

### Rewards that change

The reward of a burning task (`.burning` or `.burningPurchaseBonus`) decreases on a schedule. `rewardDropsAt` is the time of the next decrease, or `nil` when none is scheduled. Show a countdown from it, without checking `kind`:

```swift
if let dropsAt = task.rewardDropsAt, dropsAt > Date() {
    let left = RelativeDateTimeFormatter().localizedString(for: dropsAt, relativeTo: Date())
    countdownLabel.text = "Reward drops \(left)"
}
```

After a decrease, the task keeps its `id`, and the next snapshot carries the lower `reward`. A completion pays the reward at the time of completion: `AlmediaCompletedTask.actualReward` reports it, so it can be lower than the reward your app showed earlier.

### Task completions and balance changes

Use these two callbacks for moments to celebrate, such as an animation or a sound:

```swift
func almedia(_ almedia: Almedia, didCompleteTask completion: AlmediaTaskCompletion) {
    guard celebratedIDs.insert(completion.id).inserted else { return }
    celebrate(completion.task.task.title, coins: completion.task.actualReward.coins)
}
```

- `almedia(_:didCompleteTask:)` carries the completion and what it paid. `almedia(_:didChangeBalance:)` carries the balance after the change and the change itself, negative on a reversal.
- Both are historical: a completed task need not be in `progress`, and a balance change can disagree with it.
- Both can arrive twice: deduplicate on `id`.

### AlmediaMoney

Every amount is an `AlmediaRewardPoints`: `coins`, plus `inPlayerCurrency` and `inUSD` as `AlmediaMoney`, an exact `Decimal` with its currency code. `inPlayerCurrency` falls back to USD when this SDK version does not support the player's currency. All three are signed. The SDK formats nothing:

```swift
func format(_ money: AlmediaMoney) -> String? {
    let formatter = NumberFormatter()
    formatter.numberStyle = .currency
    formatter.currencyCode = money.currency
    return formatter.string(from: money.amount as NSDecimalNumber)
}
```

`AlmediaMoney` equality keeps the scale the backend sent, so `1.5` and `1.50` are not equal. Compare `amount` where only the number matters.

---

## Player events

Report player events so the backend can attribute them to the install. `track(_:)` is the one way to send one: build it with an `AlmediaEvent` factory, whose arguments are the fields that event needs.

```swift
Almedia.shared.track(.levelAchieved(level: 12, score: 3400))
Almedia.shared.track(.adImpression(network: "applovin", revenue: 0.012, currency: "USD"))
Almedia.shared.track(.custom("boss_defeated").param("boss", "hydra").dedupID(runID))
```

A purchase made with StoreKit 2, with the signed transaction for server-side verification:

```swift
let result = try await product.purchase()
if case .success(let verification) = result, case .verified(let transaction) = verification {
    Almedia.shared.track(.purchase(
        sku: transaction.productID,
        revenue: NSDecimalNumber(decimal: product.price).doubleValue,
        currency: product.priceFormatStyle.currencyCode,
        transactionID: String(transaction.id),
        receipt: AlmediaStoreReceipt(token: verification.jwsRepresentation)
    ))
    await transaction.finish()
}
```

| Factory | Notes |
|---|---|
| `levelAchieved(level:score:)` | `level` from 0. |
| `tutorialCompleted(tutorialID:success:)` | |
| `achievementUnlocked(achievementID:)` | |
| `purchase(sku:revenue:currency:transactionID:quantity:receipt:)` | `quantity` from 1 to 1,000. |
| `refund(sku:revenue:currency:transactionID:)` | Pass the refunded amount as a positive number: the SDK sends it as negative revenue. |
| `subscriptionStarted(sku:revenue:currency:transactionID:receipt:)` | |
| `trialStarted(sku:)` | |
| `adImpression(network:revenue:currency:...)` | One per impression, from your mediation SDK's impression callback. `revenue` above 0. |
| `virtualCurrencyEarned(currencyName:amount:itemID:)`, `virtualCurrencySpent(currencyName:amount:itemID:)` | `amount` from 0. |
| `registration(method:)`, `login()` | |
| `custom(_:)`, `custom(_:revenue:currency:)` | Anything else. The name must not be a standard event's name or start with `alm_`. |

- `param(_:_:)` adds a custom parameter and `dedupID(_:)` an ID the backend counts once. Both return a copy, so an event can be kept and reused.
- `setGlobalEventParam(_:to:)` adds a parameter to every later event, and keeps it across launches. A parameter set on the event wins.
- `track` never throws. An invalid event is logged as a warning and dropped. An invalid parameter or dedup ID is dropped with a warning, and the event is still sent. The limits are in the [Reference](#limits).
- If your app reports events to Adjust, `Almedia.AdjustAutoCapture.activate()` records each Adjust event as a player event too, with no Adjust dependency in the SDK. Call it once, before or after Adjust starts.
- Events ship dark until Almedia enables them for your integration.

**Never put personal data in events**: no emails, names, player IDs tied to a person, or text the player typed.

---

## App Tracking Transparency

The SDK never asks for tracking permission. If your app does:

- Add `NSUserTrackingUsageDescription` to your `Info.plist`.
- Ask before `initialize`. The SDK reads the IDFA when it initializes, and only while the player allows tracking. If the player allows tracking later, the SDK picks up the IDFA on the next launch.
- Requests that carry the IDFA go to a separate host, which the SDK's privacy manifest declares as a tracking domain. From iOS 17, the system blocks that host while the player does not allow tracking.

The SDK reads the IDFV whatever the tracking permission. The backend can turn off the SDK's own collection of either identifier. An `idfa` or `idfv` you pass in `AlmediaConfig` always wins.

---

## App Store privacy labels

The SDK's privacy manifest is part of your app's privacy report. Declare the same data in **App Store Connect > App Privacy**, or App Review flags the mismatch.

| Category | Data type | Linked to identity | Used for tracking | Purposes |
|---|---|---|---|---|
| Identifiers | Device ID | Yes | Yes | App Functionality, Third-Party Advertising |
| Identifiers | User ID | Yes | No | App Functionality |
| Usage Data | Product Interaction | Yes | No | Analytics |
| Usage Data | Advertising Data | Yes | No | Analytics |
| Purchases | Purchase History | Yes | No | Analytics, App Functionality |
| Diagnostics | Other Diagnostic Data | Yes | No | App Functionality |

- **Device ID**: the IDFV, and the IDFA while the player allows tracking.
- **User ID**: the `accountID` you pass, and the App Store app transaction ID, which the SDK reads on App Store and TestFlight installs to prevent fraud.
- **Product Interaction**: the SDK's own analytics events, such as sessions, linking and notifications.
- **Advertising Data**: the ad impressions you report. **Purchase History**: the purchases and refunds you report. Skip each one if you do not send it.
- **Other Diagnostic Data**: device checks that prevent fraud, such as simulator, jailbreak and debugger checks.

If your app already declares one of these for its own reasons, make sure the entry includes the purposes and attributes above.

---

## Logging

The SDK says nothing unless you pass a logger to `initialize`:

```swift
struct ConsoleLogger: AlmediaLogger {
    func log(level: AlmediaLogLevel, tag: String, message: String) {
        guard level >= .info else { return }
        print("[\(tag)] \(level.rawValue): \(message)")
    }
}

Almedia.shared.initialize(config: config, logger: ConsoleLogger())
```

Levels, from the most detailed: `verbose`, `debug`, `info`, `warning`, `error`. They compare, so `level >= .warning` filters. The levels are chosen so that `error` is safe to route to a crash reporter:

| Level | What it means |
|---|---|
| `error` | Something worth a look: the backend rejected a request, a response could not be decoded, the SDK turned itself off, or an internal fault. |
| `warning` | The SDK handled it: lost connectivity, or a call, a config or an event it could not take. It retries what it can. |
| `info` | The lifecycle: initialization, status changes, screens and the calls that did nothing. |
| `debug`, `verbose` | Requests, retries and details, for development. |

- `tag` names the part of the SDK, such as `Almedia.Lifecycle`, `Almedia.Linking`, `Almedia.Network`, `Almedia.Poll` or `Almedia.Tracking`.
- The SDK can call the logger from any thread. Keep it fast and thread-safe, or hand the entries to `os.Logger`.
- Pass a logger at least in development builds: most "nothing happens" questions are answered by an `info` line.

---

## Error handling

`almedia(_:didFailWith:)` reports errors, and `almedia(_:didFailLinkingWith:)` reports a failed linking attempt. Errors are not fatal: the SDK keeps running and can recover on the next status refresh.

```swift
func almedia(_ almedia: Almedia, didFailWith error: AlmediaError) {
    print("Almedia: \(error.localizedDescription)")
}
```

- Offline failures in work the SDK does on its own, such as polling, status refreshes and event delivery, are logged as warnings and retried, never reported.
- `initialize` reports offline, because your app is waiting for the first status: `disabled` when the configuration cannot be fetched, `networkFailure` when the status that follows cannot.
- `localizedDescription` gives a message for your logs.
- Do not retry from `didFailWith` in a loop. The SDK retries its own requests, and refreshes the status when your app returns to the foreground.

The [Reference](#errors) lists every error and when it fires.

---

## Crash symbolication

The XCFramework carries the dSYM of its device build. Xcode adds it to your app's archive, so your crash reporter's dSYM upload symbolicates SDK frames with no extra step.

---

## Compatibility and upgrades

- Versions follow [Semantic Versioning](https://semver.org) and match the Almedia Android SDK and Unity package. Breaking changes come only with a new major version. A published version never changes.
- Pin an exact version and read the [changelog](../CHANGELOG.md) before you move to a new one.

### Enums that can grow

The SDK's enums can gain cases in a minor version: `AlmediaStatus.Link`, `AlmediaNotAvailableReason`, `AlmediaBlockedReason`, `AlmediaError`, `AlmediaScreen`, `AlmediaInAppScreenResult`, `AlmediaNotificationAction`, `AlmediaNotificationDisplay`, `AlmediaFeature`, `AlmediaPlacementType`, `AlmediaLogLevel` and `AlmediaButtonState.Source`. Add `@unknown default` to every `switch` over one: without it the compiler warns, and in the Swift 6 language mode the switch does not compile.

```swift
switch status.link {
case .linked:
    linkedBadge.isHidden = false
case .notInitialized, .disabled, .eligible, .notAvailable, .blocked:
    linkedBadge.isHidden = true
@unknown default:
    linkedBadge.isHidden = true
}
```

Some values are open sets instead: `AlmediaTaskKind`, `AlmediaButtonState.Indicator`, and `AlmediaButtonNotification.Display`, `Icon` and `Effect`. A value this SDK does not name still arrives, with the backend's name in `rawValue`. Compare with the named values, and give everything else a fallback.

---

## Test your integration

Point development builds at Almedia's testing backend, so test sessions and events stay out of production. Your Almedia integration manager gives you its address. Keep your usual integration key.

```swift
#if DEBUG
let backend = AlmediaBackend.custom(url: URL(string: "https://<testing-backend-host>")!)
#else
let backend = AlmediaBackend.production
#endif

let config = AlmediaConfig(integrationKey: "YOUR_INTEGRATION_KEY", backend: backend)
```

- **URL rules.** An origin only, such as `https://host` or `https://host:port`, with no path, query or credentials. `http://` works only for `localhost`, `127.0.0.1` and private IPv4 addresses. A production host is rejected: use `.production`. An invalid URL fails `initialize` with `invalidConfiguration`, and the SDK never falls back to production.
- **The IDFA.** Requests that carry the IDFA go to `attURL`. Without one, the IDFA is never sent. To test IDFA behavior, pass the testing backend as `attURL` too.
- **Switching backends** drops the stored message position and the queued events: they belong to the backend that produced them.
- Every session on a custom backend logs a warning that names it.
- TestFlight builds are usually Release builds, so `#if DEBUG` keeps them on production. To test a TestFlight build on the testing backend, use a build setting of your own: the SDK allows the testing backend in TestFlight builds.

**Before you release.** An App Store build that still has the testing backend talks to production, and reports `invalidConfiguration` at every launch so you notice. The SDK asks StoreKit how the app was installed. A build it cannot confirm as an Xcode, TestFlight, development or ad hoc build counts as an App Store build.

---

## Troubleshooting

**`status.link` stays `.notInitialized`.**
Check that `initialize` runs, and that `almedia(_:didFailWith:)` reports nothing first: `invalidConfiguration` for the config, `networkFailure` when the device is offline. With a logger, look for `Initialization started` and `Status resolved` lines. The SDK asks again when your app returns to the foreground.

**`status.link` is `.disabled` right after launch.**
The configuration could not be fetched: the device was offline, or the backend refused the integration key. The log says `Config fetch failed`. The SDK tries again on the next launch.

**`status.link` is `.notAvailable` on one device.**
Below iOS 16 the SDK does not run. Otherwise the backend decided, and `reason` and `rawReason` say why.

**An entry point never shows.**
Show it from its flag, not from `link`. Check that `disabledFeatures` does not hide it.

**`almedia(_:didPresent:)` does not fire when the player links.**
The backend sent the player to the browser or the Freecash app, and your app went to the background instead. Handle it with your app's usual lifecycle.

**A delegate stops receiving events.**
The SDK holds delegates weakly. Keep a strong reference to the object, for example as a property of your app delegate or a `@StateObject` of your `App`.

**Notifications never arrive.**
The backend decides which players get messages. Check `disabledFeatures` for `.notifications` and `.messages`, and whether your app called `stopNotificationPolling()` in an earlier launch: the choice is stored. Polling runs only in the foreground.

**Events do not show up.**
Look for warnings with the `Almedia.Tracking` tag: an invalid event is dropped. A `track` call before `initialize` reports `invalidState`. Events ship dark until Almedia enables them for your integration.

**An App Store build reports `invalidConfiguration`.**
The build still sets the testing backend. Keep `AlmediaBackend.custom` out of release builds.

**A `switch` over an SDK enum warns, or does not compile in the Swift 6 language mode.**
Add `@unknown default`, see [Enums that can grow](#enums-that-can-grow).

**The compiler reports a main actor-isolated call from a nonisolated context.**
The SDK's API runs on the main actor, see [Threading](#threading).

For anything not covered here, contact your Almedia integration manager.

---

## Reference

### Almedia

| Member | What it does |
|---|---|
| `shared` | The SDK instance. |
| `initialize(config:logger:)` | Starts the SDK, see [Initialize the SDK](#initialize-the-sdk). |
| `delegate` | A single delegate slot, held weakly. |
| `addDelegate(_:)`, `removeDelegate(_:)` | More delegates, held weakly and called after `delegate`, in the order added. |
| `status` | Where the player stands with Link, and which screens can open. |
| `progress` | The latest progress snapshot, or `nil`. |
| `buttonState` | What the Link button shows, or `nil` to hide it. |
| `startLinking(placement:)` | Starts linking while `canShowLink` is true. |
| `showRewardHub()`, `showOffer()`, `showBoost(network:revenue:currency:reward:)` | Open an SDK screen while its flag is true, else only log. |
| `performAction(for:)` with an `AlmediaNotification` | Runs a notification's action. |
| `performButtonAction()` | Runs a tap on the Link button. |
| `performAction(for:)` with an `AlmediaButtonNotification` | Runs a tap on a button notification. |
| `startNotificationPolling()`, `stopNotificationPolling()` | The player's polling switch, stored across launches. |
| `fetchNotifications()` | Fetches once, now. |
| `track(_:)` | Reports a player event. |
| `setGlobalEventParam(_:to:)`, `removeGlobalEventParam(_:)`, `clearGlobalEventParams()` | Parameters added to every later event, kept across launches. |
| `Almedia.AdjustAutoCapture.activate()` | Records each Adjust event as a player event. |

### AlmediaDelegate

| Callback | Required | Fires when |
|---|---|---|
| `almedia(_:didChangeStatus:)` | Yes | The status changed, the first status after `initialize` included. |
| `almedia(_:didFailLinkingWith:)` | Yes | A linking attempt failed. |
| `almedia(_:didFailWith:)` | Yes | Any other error. |
| `almedia(_:didCompleteLinkingAt:)` | No | The player linked during this session. |
| `almediaDidCancelLinking(_:)` | No | The player closed the linking web view without linking. |
| `almedia(_:didPresent:)` | No | An SDK screen is about to show. |
| `almedia(_:didDismiss:result:)` | No | That screen is gone. |
| `almedia(_:didReceiveNotifications:)` | No | A batch of notifications arrived. |
| `almedia(_:didRequestInGameRewardGrant:)` | No | The backend asks your app to credit in-game rewards. |
| `almedia(_:didUpdateProgress:)` | No | A newer progress snapshot arrived, or `nil` when the snapshot was dropped. |
| `almedia(_:didCompleteTask:)` | No | The backend reported a completed task. |
| `almedia(_:didChangeBalance:)` | No | The backend reported a balance change. |
| `almedia(_:didChangeButtonState:)` | No | What the Link button shows changed. |
| `almedia(_:didReceiveButtonNotifications:)` | No | A batch of Link button messages arrived. |

### Callback order around an SDK screen

1. `almedia(_:didPresent:)`
2. `almedia(_:didDismiss:result:)`, as soon as the screen is gone.
3. `almedia(_:didChangeStatus:)`, if the status refresh after the screen changed the status.
4. `almedia(_:didCompleteLinkingAt:)`, if the player linked during the screen.
5. For the linking screen only, if the player did not link: `almediaDidCancelLinking(_:)` when the player closed it, or `almedia(_:didFailLinkingWith:)` when it failed to load. They wait for the status refresh, because the outcome depends on it.

A link detected while the screen is still up updates the status at once, and holds `almedia(_:didCompleteLinkingAt:)` until right after `didDismiss`.

### Delivery

- `almedia(_:didChangeStatus:)` fires only for a change.
- `almedia(_:didUpdateProgress:)` fires only for a newer snapshot, or with `nil` when the snapshot is dropped.
- Notifications, grants, task completions, balance changes and button notifications can arrive more than once, for example after a crash. Deduplicate on `id`.
- A message that belongs to a previous account or session is dropped, never delivered.

### Errors

| Error | Delivered by | When |
|---|---|---|
| `invalidConfiguration(_:)` | `didFailWith` | `initialize` with a blank integration key, a polling interval below 5 seconds, or an invalid custom backend. Also an App Store build with the testing backend, which keeps running on production. |
| `networkFailure` | `didFailWith` | A request your app is waiting on did not reach the backend: offline, DNS, timeout or TLS. The SDK retries before it reports. |
| `serverError` | `didFailWith` | The backend answered with a 5xx error. |
| `rateLimited` | `didFailWith` | The backend answered 429. Try later. |
| `disabled` | `didFailWith` | The killswitch is on for your app, or the configuration could not be fetched at launch. Also `startLinking(placement:)` while the SDK is off. |
| `unexpected` | `didFailWith` | A request the backend rejected, a response the SDK could not read, or an internal SDK error. Send the logs to your Almedia integration manager. |
| `linkingFailed(_:)` | `didFailLinkingWith` | No linking URL for an eligible player, the system did not open the link, or the linking page failed to load. |
| `invalidState(_:)` | `didFailWith` | A call the current state does not allow: before `initialize`, `startLinking` while the player cannot link, `fetchNotifications()` while messages are off, `showBoost` with invalid input, or iOS below 16. |

### Limits

| Value | Limit | Outside the limit |
|---|---|---|
| `notificationsPollingInterval` | 5 seconds to an hour, rounded up to whole seconds | Below 5 or not a number: `invalidConfiguration`. Above an hour: an hour. |
| `trafficSource`, `meta1` to `meta4` | 250 UTF-8 bytes each | Left off the linking link, with a warning |
| Custom event name | 1 to 100 characters, not a standard name, no `alm_` prefix | Event dropped |
| Text fields of standard events, such as `sku` and `transactionID` | 1 to 256 characters | Event dropped |
| `revenue` | A finite number from 0 to 1,000,000,000. Above 0 for `adImpression`. | Event dropped |
| `currency` | An ISO 4217 code, such as `USD`. The SDK checks only that it is three letters, and upper-cases it. | Event dropped |
| Parameter key | 1 to 40 characters | Parameter dropped |
| Parameter string value | Up to 1,000 characters | Parameter dropped |
| Parameters per event | 25. Over 25, the alphabetically first keys stay. | The rest dropped |
| Global parameters | 10 | A new key is ignored |
| `dedupID` | 1 to 256 characters | Dedup ID dropped, event sent |

### Coming from the Unity package

- The native package draws nothing outside its own screens: no Link button, link popup, offer popup, notification card or list. Your app draws them from `buttonState`, the notification callbacks and `status`, and `showOffer()` opens the offer screen directly.
- Callbacks are delegate methods instead of C# events. A cancelled or failed linking attempt has its own callback.
- Timestamps arrive as `Date` and URLs as `URL`.
- One integration key per platform: pass the iOS key.
- A release build with the testing backend still builds. The SDK switches an App Store build to production at runtime and reports `invalidConfiguration`.
