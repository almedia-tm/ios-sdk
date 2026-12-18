# Changelog

All notable changes to the Almedia SDK for iOS. Versions follow [Semantic Versioning](https://semver.org) and match the Almedia Android SDK and Unity package.

## [2.0.1] - 2026-12-18

### Changed
- A delegate registered after the first status, with `addDelegate(_:)` or `delegate`, hears the current status once, through `almedia(_:didChangeStatus:)`. An app that passes `Almedia.shared.status` to its own handler after registering now gets the status twice: drop that call.

### Fixed
- Videos on SDK screens opening only in the fullscreen player, after a tap. They now play inline and autoplay.

## [2.0.0] - 2026-12-06

### Added
- The Almedia SDK for iOS as a Swift package for native apps.
  - Account linking with Freecash through `startLinking(placement:)`, and the reward hub, offers and boosts through `showRewardHub()`, `showOffer()` and `showBoost(network:revenue:currency:reward:)`. Every `AlmediaStatus` says which of them the player can open.
  - Reward notifications through `almedia(_:didReceiveNotifications:)`, with their actions run by `performAction(for:)`, and in-game reward grants through `almedia(_:didRequestInGameRewardGrant:)`.
  - The player's balance, earnings and tasks in `progress`, with `almedia(_:didUpdateProgress:)`, `almedia(_:didCompleteTask:)` and `almedia(_:didChangeBalance:)`.
  - The Link button: `buttonState` says what it shows, the delegate reports each change and the button notifications, and `performButtonAction()` and `performAction(for:)` run a tap on the button or on a button notification. Declare `linkButton` in `disabledFeatures` when your app has no Link button.
  - Player events through `track(_:)`, and Adjust events captured with `Almedia.AdjustAutoCapture.activate()`.
  - Several delegates at once with `addDelegate(_:)`, features your app hides declared with `disabledFeatures`, and a testing backend for development builds.
  - A privacy manifest, and the dSYM of the device build so crash reports symbolicate SDK frames.
