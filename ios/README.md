# Map Server — native iOS app + lock-screen widget

Ready-to-open Xcode project. No manual target assembly.

## Run on iPhone
1. Clone repo, open `ios/MapServer.xcodeproj` in Xcode.
2. Click blue MapServer project icon → Targets → MapServer →
   Signing & Capabilities → Team: pick your Apple ID.
   Repeat for MapWidget target, same Team.
   (No team listed: Xcode → Settings → Accounts → + → Apple ID.)
3. Plug in iPhone, select it at top as run destination, press ▶ Run.
4. First run: iPhone Settings → General → VPN & Device Management →
   trust your developer certificate. Allow location in the app.

Free Apple ID signing expires after 7 days; re-run from Xcode to renew.
Paid developer account ($99/yr) enables TestFlight and 1-year signing.

## Lock-screen widget
Long-press lock screen → Customize → tap widget area → add
**Map Server Directions**. Shows e.g. `➤ Mark 1 2.31 mi 74° E`.
Updates on GPS fixes from the app and every 5 minutes.

## Notes
- App Groups (`group.com.charliemcdaniel.mapserver`) pre-wired in
  entitlements for both targets; Xcode registers it on first build.
- CarPlay needs a special Apple entitlement approval; not included.
- Offline topo: use the web app's Offline button (repo root).
