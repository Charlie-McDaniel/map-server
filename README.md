# Map Server

Live, offline-capable military-style map. First area: **San Diego County, CA**.
Built as a PWA so it loads on iPhone (tested target: iPhone 14 Pro Max) with no App Store install.

## Features
- **Live location** — tap Locate; position updates as you move, with accuracy ring.
- **Military grid** — position and tapped points shown as MGRS grid reference plus lat/lon.
- **Topo base map** — USGS National Map topo (contours, trails, hydrography), switchable to street / satellite.
- **Offline** — frame an area, tap Offline; tiles for zooms 10–15 are cached on the phone and the map works with no signal.
- **Print a section** — tap Select, drag a box over the section, it frames it; tap Print (iPhone: Share → Print, or screenshot).

## Use on iPhone
1. Open the GitHub Pages URL in Safari.
2. Share → **Add to Home Screen**. It then opens full-screen like an app.
3. Allow location when asked.
4. Before heading out of coverage: frame your area, tap **Offline**, wait for "Offline ready".

## Run locally
Any static server, e.g. `python3 -m http.server 8000`, then open `http://localhost:8000`.
Location and offline caching need HTTPS (GitHub Pages provides it) or localhost.

## Notes
- Map data: USGS National Map, OpenStreetMap, Esri World Imagery.
- Offline cache is per-device and per-area; big areas are refused (>4000 tiles) — zoom in and save in pieces.
