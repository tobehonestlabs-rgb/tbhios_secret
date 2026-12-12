# TBH iOS

Native iOS app for TBH (To Be Honest), written in SwiftUI. Feature reference: the Android app.

- **Minimum iOS:** 15.0 (iPhone 6s / 7 and newer)
- **Bundle id:** `com.tbhonest.app`
- **Backend:** Supabase (public anon key only) + the TBH web API at `https://www.tbht.link/api/*`

## Building

There is no committed `.xcodeproj`. The project is described in `project.yml` and generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen).

**Cloud (default).** Every push runs `.github/workflows/ios-build.yml` on a macOS runner and uploads an unsigned `TBH-unsigned.ipa` as a build artifact. Install it on an iPhone with Sideloadly using your Apple ID.

**On a Mac.**

```sh
brew install xcodegen
xcodegen generate
open TBH.xcodeproj
```

## Security rules

- The app only ships the Supabase **anon/publishable** key. Never add a service-role key.
- Requests to Supabase carry the signed-in user's access token, so Row Level Security applies.
- Anything that needs admin rights (delete account, open a conversation, mark a message read) goes through the web API with `Authorization: Bearer <access_token>`.
- The App Store review demo account's password goes in App Store Connect review notes, never in code or this README.

## What works with a free Apple ID (Sideloadly)

Everything except push notifications and Sign in with Apple, which need the paid Apple Developer Program. Sideloaded builds expire after 7 days and must be reinstalled.

## Layout

```
TBH/
  App/            entry point, AppDelegate (push, deep links)
  Core/           networking (SupabaseManager), models, storage, localisation, StoreKit
  DesignSystem/   colours, fonts, shared components, iOS 15 compatibility helpers
  Features/       Auth, Onboarding, Main, Messages, Chat, Pro, Settings
  Resources/      assets, fonts, onboarding video, Info.plist
```
