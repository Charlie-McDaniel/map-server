package com.charliemcdaniel.mapserver

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.widget.Button
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.core.app.ActivityCompat
import org.osmdroid.config.Configuration
import org.osmdroid.tileprovider.tilesource.OnlineTileSourceBase
import org.osmdroid.tileprovider.tilesource.TileSourceFactory
import org.osmdroid.util.BoundingBox
import org.osmdroid.util.GeoPoint
import org.osmdroid.util.MapTileIndex
import org.osmdroid.views.MapView
import org.osmdroid.views.overlay.Marker
import org.osmdroid.views.overlay.Polyline
import org.osmdroid.views.overlay.mylocation.GpsMyLocationProvider
import org.osmdroid.views.overlay.mylocation.MyLocationNewOverlay
import kotlin.math.*

/**
 * Map Server for Android: live tracking, marks, bearing guidance,
 * offline tile download (osmdroid cache), home/lock-screen widget.
 * San Diego County first, USGS topo base map.
 */
class MainActivity : AppCompatActivity(), LocationListener {

    private lateinit var map: MapView
    private lateinit var guidance: TextView
    private var myLocation: MyLocationNewOverlay? = null
    private var lastLocation: Location? = null
    private var guideLine: Polyline? = null

    private val prefs by lazy { getSharedPreferences("mapserver", Context.MODE_PRIVATE) }

    // USGS National Map topo tiles (same source as the web app)
    private val usgsTopo = object : OnlineTileSourceBase(
        "USGSTopo", 0, 16, 256, "",
        arrayOf("https://basemap.nationalmap.gov/arcgis/rest/services/USGSTopo/MapServer/tile/")
    ) {
        override fun getTileURLString(pMapTileIndex: Long): String {
            val z = MapTileIndex.getZoom(pMapTileIndex)
            val x = MapTileIndex.getX(pMapTileIndex)
            val y = MapTileIndex.getY(pMapTileIndex)
            return baseUrl + "$z/$y/$x"
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Configuration.getInstance().load(this, prefs)
        Configuration.getInstance().userAgentValue = packageName
        setContentView(R.layout.activity_main)

        map = findViewById(R.id.map)
        guidance = findViewById(R.id.guidance)
        map.setTileSource(usgsTopo)
        map.setMultiTouchControls(true)
        map.controller.setZoom(10.0)
        map.controller.setCenter(GeoPoint(32.9, -116.9)) // San Diego County
        map.setScrollableAreaLimitDouble(BoundingBox(33.51, -116.07, 32.53, -117.60))

        // Long-press drops a mark
        map.overlays.add(object : org.osmdroid.views.overlay.Overlay() {
            override fun onLongPress(e: android.view.MotionEvent, mapView: MapView): Boolean {
                val p = mapView.projection.fromPixels(e.x.toInt(), e.y.toInt()) as GeoPoint
                addMark(p)
                return true
            }
        })

        restoreMark()

        findViewById<Button>(R.id.btn_center).setOnClickListener {
            lastLocation?.let {
                map.controller.animateTo(GeoPoint(it.latitude, it.longitude))
                map.controller.setZoom(15.0)
            } ?: toast("Waiting for GPS fix…")
        }
        findViewById<Button>(R.id.btn_offline).setOnClickListener { downloadOffline() }
        findViewById<Button>(R.id.btn_clear).setOnClickListener {
            prefs.edit().clear().apply()
            map.overlays.removeAll { it is Marker }
            guideLine?.let { map.overlays.remove(it) }
            guidance.text = "Long-press map to drop a mark"
            DirectionsWidget.updateAll(this)
            map.invalidate()
        }

        startLocation()
    }

    private fun addMark(p: GeoPoint) {
        val name = "Mark"
        prefs.edit()
            .putString("target_name", name)
            .putFloat("target_lat", p.latitude.toFloat())
            .putFloat("target_lng", p.longitude.toFloat())
            .apply()
        map.overlays.removeAll { it is Marker }
        val marker = Marker(map).apply {
            position = p
            title = name
            setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_BOTTOM)
        }
        map.overlays.add(marker)
        updateGuidance()
        DirectionsWidget.updateAll(this)
        map.invalidate()
        toast("Marked. Guidance below, widget updated.")
    }

    private fun restoreMark() {
        if (!prefs.contains("target_lat")) return
        val p = GeoPoint(
            prefs.getFloat("target_lat", 0f).toDouble(),
            prefs.getFloat("target_lng", 0f).toDouble()
        )
        val marker = Marker(map).apply {
            position = p
            title = prefs.getString("target_name", "Mark")
            setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_BOTTOM)
        }
        map.overlays.add(marker)
    }

    private fun startLocation() {
        if (ActivityCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION)
            != PackageManager.PERMISSION_GRANTED
        ) {
            ActivityCompat.requestPermissions(
                this, arrayOf(Manifest.permission.ACCESS_FINE_LOCATION), 1
            )
            return
        }
        myLocation = MyLocationNewOverlay(GpsMyLocationProvider(this), map).apply {
            enableMyLocation()
            enableFollowLocation()
        }
        map.overlays.add(myLocation)

        val lm = getSystemService(Context.LOCATION_SERVICE) as LocationManager
        lm.requestLocationUpdates(LocationManager.GPS_PROVIDER, 1000L, 1f, this)
        lm.requestLocationUpdates(LocationManager.NETWORK_PROVIDER, 1000L, 1f, this)
    }

    override fun onLocationChanged(location: Location) {
        lastLocation = location
        prefs.edit()
            .putFloat("last_lat", location.latitude.toFloat())
            .putFloat("last_lng", location.longitude.toFloat())
            .apply()
        updateGuidance()
        DirectionsWidget.updateAll(this)
    }

    private fun updateGuidance() {
        val me = lastLocation ?: return
        if (!prefs.contains("target_lat")) return
        val tLat = prefs.getFloat("target_lat", 0f).toDouble()
        val tLng = prefs.getFloat("target_lng", 0f).toDouble()
        val name = prefs.getString("target_name", "Mark")
        val results = FloatArray(2)
        Location.distanceBetween(me.latitude, me.longitude, tLat, tLng, results)
        val dist = results[0].toDouble()
        val brg = (results[1].toDouble() + 360) % 360
        val compass = arrayOf("N", "NE", "E", "SE", "S", "SW", "W", "NW")[
            (brg / 45).roundToInt() % 8
        ]
        val distText = if (dist < 1000) "${dist.roundToInt()} m"
                       else String.format("%.2f mi", dist / 1609.34)
        guidance.text = "➤ $name: $distText at ${brg.roundToInt()}° $compass"

        guideLine?.let { map.overlays.remove(it) }
        guideLine = Polyline(map).apply {
            setPoints(listOf(GeoPoint(me.latitude, me.longitude), GeoPoint(tLat, tLng)))
            outlinePaint.color = android.graphics.Color.YELLOW
            outlinePaint.strokeWidth = 4f
        }
        map.overlays.add(guideLine)
        map.invalidate()
    }

    /** Cache tiles for the visible area, zooms 10-15, for offline use. */
    private fun downloadOffline() {
        val bb = map.boundingBox
        toast("Saving this area for offline… keep app open.")
        Thread {
            try {
                val cacheManager = org.osmdroid.tileprovider.cachemanager.CacheManager(map)
                cacheManager.downloadAreaAsync(this, bb, 10, 15,
                    object : org.osmdroid.tileprovider.cachemanager.CacheManager.CacheManagerCallback {
                        override fun onTaskComplete() {
                            runOnUiThread { toast("Offline ready for this area.") }
                        }
                        override fun updateProgress(progress: Int, currentZoomLevel: Int,
                                                    zoomMin: Int, zoomMax: Int) {}
                        override fun downloadStarted() {}
                        override fun setPossibleTilesInArea(total: Int) {}
                        override fun onTaskFailed(errors: Int) {
                            runOnUiThread { toast("Offline save finished with $errors errors.") }
                        }
                    })
            } catch (e: Exception) {
                runOnUiThread { toast("Offline save failed: ${e.message}") }
            }
        }.start()
    }

    private fun toast(msg: String) = Toast.makeText(this, msg, Toast.LENGTH_LONG).show()

    override fun onResume() { super.onResume(); map.onResume() }
    override fun onPause() { super.onPause(); map.onPause() }
}
