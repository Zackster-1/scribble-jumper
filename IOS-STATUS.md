# Scribble Jumper — iOS status note

The game is complete and fully playable on desktop (Windows/Linux/Mac) with
Godot 4.2. See the main README for details.

## iOS attempt (December 2026)

We tried building an iOS IPA via Codemagic CI (free tier, Mac mini M2 runner)
for sideloading with Sideloadly on a free Apple ID. The pipeline works end to
end EXCEPT the final code-signing step:

- Xcode 27 (what the CI runner has) **requires an Apple Developer provisioning
  profile for any device build** — free personal certificates cannot create
  them without Xcode on a Mac at least once.
- Ad-hoc signing (`-` identity) is explicitly rejected by the iOS 27 SDK.
- This is an Apple platform restriction, not a project or CI bug.

### What works (verified)
- Godot 4.2.2 headless iOS export on macOS (Xcode project generation)
- The full build pipeline: download, import, export, compile steps
- Deployment target patched to 15.0+ for Xcode 27 compatibility

### If you want iOS again — the easy way
1. Borrow any Mac (30 minutes is enough), install Xcode (free)
2. Open this project in Godot for Mac, export the iOS Xcode project
3. Open it in Xcode, sign in with your free Apple ID under Signing & Capabilities
4. Xcode generates provisioning automatically; connect the iPhone and Run

This path skips every CI/signing problem entirely.