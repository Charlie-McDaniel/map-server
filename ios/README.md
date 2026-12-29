# Map Server — native iOS app + lock-screen widget

SwiftUI app with live tracking, marks, and bearing guidance, plus a
WidgetKit lock-screen widget showing distance + bearing to your mark.
The web app in the repo root still works without any of this.

## Build (needs a Mac with Xcode, once)
1. Xcode → File → New → Project → iOS App, name `MapServer`.
2. Replace the generated Swift files with `MapServer/*.swift` here.
3. File → New → Target → Widget Extension, name `MapWidget`
   (uncheck "Include Live Activity" / configuration intent).
4. Replace the widget target's Swift file with `MapWidget/MapWidget.swift`,
   and add `MapServer/Shared.swift` to BOTH targets
   (select file → File Inspector → Target Membership: check both).
5. Both targets: Signing & Capabilities → + App Groups →
   `group.com.charliemcdaniel.mapserver`.
6. App target Info: add `NSLocationWhenInUseUsageDescription`
   ("Shows your live position and guidance to marks.").
7. Plug in iPhone, select it as run destination, press Run.
   Free Apple ID signing works; app expires after 7 days and needs
   re-running from Xcode. Paid developer account = 1 year / TestFlight.

## Lock-screen widget
Long-press lock screen → Customize → tap widget area → add
**Map Server Directions**. Shows e.g. `➤ Mark 1 2.31 mi 74° E`.
Updates when the app gets GPS fixes and every 5 minutes.

## Notes
- Widget reads the last position the app saved; keep the app running
  (or recently opened) for fresh guidance.
- Offline maps: Apple Maps data caches areas you have viewed;
  for guaranteed offline topo, use the web app's Offline button.
