# Map Server — Android APK

Standalone Android app: live tracking, long-press marks, bearing
guidance, offline tile download, home/lock-screen directions widget.
USGS topo base map, San Diego County first. No Google services needed
(osmdroid + OpenStreetMap/USGS tiles).

## Get the APK (no computer needed)
GitHub builds it automatically on every push to `android/`:
1. Repo → **Actions** tab → latest "Build Android APK" run.
2. Download the **map-server-apk** artifact, unzip, get `app-debug.apk`.
3. Copy to Android phone, tap to install
   (allow "install unknown apps" for your browser/file app when asked).

Debug APK is signed with the standard debug key — fine for personal
use and sideloading, not for Play Store.

## Use
- Allow location. Position tracks live, map follows.
- **Long-press** map: drop a mark. Guidance bar shows distance +
  bearing, updates as you move.
- **⬇ Offline**: frame an area first, then tap — tiles zooms 10–15
  cache on the phone for no-signal use.
- **Widget**: long-press home screen → Widgets → Map Server
  Directions. Shows e.g. `➤ Mark 2.31 mi 74° E`, tap opens app.

## Build locally
Android Studio: open this `android/` folder, Run. Or CLI:
`gradle assembleDebug` (JDK 17, Android SDK 34).
