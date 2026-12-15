# FBQuickTweak v2

Theos tweak project for the Facebook iOS app.

## Build on GitHub Actions

1. Push to `main`, or open **Actions → Build FBQuickTweak → Run workflow**.
2. Open the completed workflow run.
3. Download the `FBQuickTweak-rootless` artifact. It contains the built `.deb`.

## Build locally

Requires Theos and an iOS SDK:

```sh
make package THEOS_PACKAGE_SCHEME=rootless FINALPACKAGE=1
```

## Target

- Process bundle: `com.facebook.Facebook`
- Architectures: `arm64 arm64e`
- Package scheme: rootless
- Minimum SDK deployment target: iOS 15.0

## Notes

This is an injected jailbreak tweak, not a normal App Store app. It requires a compatible jailbreak/injection environment and a compatible Facebook build. The build workflow only compiles and packages the tweak; it does not sign or install it on a device.
