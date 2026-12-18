# Almedia SDK for iOS

The Almedia SDK connects your iOS app to Freecash. Players who link a Freecash account earn real cash rewards for playing, which lifts engagement, retention and LTV. The SDK runs linking, the reward hub, offers and boosts in its own screens. Your app decides where the entry points go.

This README is the quick start. The [integration guide](Documentation/integration-guide.md) covers everything else: the Link button, notifications, progress, reward grants, privacy, errors and upgrades.

## Requirements

- An iOS deployment target of 13.0, and Xcode 16. The SDK is active from iOS 16. Below that, `status.link` becomes `.notAvailable`.
- An **integration key** from your Almedia integration manager.

## Installation

In Xcode, choose **File > Add Package Dependencies...**, enter `https://github.com/almedia-tm/ios-sdk`, pick the **Exact Version** `2.0.1` and add the `AlmediaSDK` library to your app target. In a `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/almedia-tm/ios-sdk", exact: "2.0.1")
],
targets: [
    .target(
        name: "YourApp",
        dependencies: [.product(name: "AlmediaSDK", package: "ios-sdk")]
    )
]
```

Xcode embeds the framework with its privacy manifest. If your app asks for tracking permission, see [App Tracking Transparency](Documentation/integration-guide.md#app-tracking-transparency).

## Quick Start

Initialize once, early at launch. In a SwiftUI app, make the same call from your `App`'s `init()`.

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

Show each entry point only while its `canShow…` flag is true, and open the screen when the player taps it:

```swift
final class HomeViewController: UIViewController, AlmediaDelegate {
    private let linkButton = UIButton(type: .system)
    private let rewardHubButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        linkButton.addTarget(self, action: #selector(linkTapped), for: .touchUpInside)
        rewardHubButton.addTarget(self, action: #selector(rewardHubTapped), for: .touchUpInside)
        Almedia.shared.addDelegate(self)
    }

    func almedia(_ almedia: Almedia, didChangeStatus status: AlmediaStatus) {
        render(status)
    }

    func almedia(_ almedia: Almedia, didFailLinkingWith error: AlmediaError) {}

    func almedia(_ almedia: Almedia, didFailWith error: AlmediaError) {}

    private func render(_ status: AlmediaStatus) {
        linkButton.isHidden = !status.canShowLink
        rewardHubButton.isHidden = !status.canShowRewardHub
    }

    @objc private func linkTapped() {
        Almedia.shared.startLinking(placement: .banner)
    }

    @objc private func rewardHubTapped() {
        Almedia.shared.showRewardHub()
    }
}
```

A delegate added after the SDK has its status hears that status once, so the screen needs no separate read of `Almedia.shared.status`.

The API runs on the main actor, and delegate callbacks arrive on the main thread. If Almedia grants in-game rewards in your app, also implement `almedia(_:didRequestInGameRewardGrant:)`: the SDK credits nothing itself.

## Player events

```swift
Almedia.shared.track(.levelAchieved(level: 12, score: 3400))
```

`track(_:)` never throws. Never put personal data in events.

## Test your integration

Point development builds at Almedia's testing backend, so test sessions and events stay out of production. To see the SDK's logs, pass a logger, see [Logging](Documentation/integration-guide.md#logging).

```swift
#if DEBUG
let backend = AlmediaBackend.custom(url: URL(string: "https://<testing-backend-host>")!)
#else
let backend = AlmediaBackend.production
#endif

let config = AlmediaConfig(integrationKey: "YOUR_INTEGRATION_KEY", backend: backend)
```

## Upgrades

Versions follow [Semantic Versioning](https://semver.org) and match the Almedia Android SDK and Unity package. Pin an exact version, and read the [changelog](CHANGELOG.md) before you upgrade. Add `@unknown default` to every `switch` over an SDK enum, see [Enums that can grow](Documentation/integration-guide.md#enums-that-can-grow). The XCFramework carries its dSYM, so your crash reporter symbolicates SDK frames.

## Support

Contact your Almedia integration manager.

## License

Use of the SDK is governed by [LICENSE.md](LICENSE.md). Third-party notices are in [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
