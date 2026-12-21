# Kura Native iOS (Phase 1 — SwiftUI + iOS 26 Liquid Glass)

Native iOS companion for Kura Personal Finance built with SwiftUI, native iOS 26 Liquid Glass (`.glassEffect()` + Floating Liquid Glass `TabView`), local offline-first storage, and optional 2-way Google Sheet (`Code.gs`) sync.

## 1-Tap Build & Update (Zero Mac Needed)
- Push to `main` or trigger **Actions -> Build Kura iOS** (or via iPhone Shortcut).
- GitHub Actions (`macos-26` / Xcode 26) generates `Kura.xcodeproj` via XcodeGen, compiles an unsigned `Kura.ipa`, publishes a GitHub Release, and updates `docs/source.json` for SideStore / AltStore.
