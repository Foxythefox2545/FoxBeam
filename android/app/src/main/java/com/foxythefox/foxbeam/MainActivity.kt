package com.foxythefox.foxbeam

import android.Manifest
import android.app.Activity
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast

class MainActivity : Activity() {
    private lateinit var status: TextView
    private lateinit var list: LinearLayout
    private var scanning = false
    private val seen = mutableSetOf<String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.rgb(5, 15, 29)
        window.navigationBarColor = Color.rgb(5, 15, 29)
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(24, 36, 24, 24)
            setBackgroundColor(Color.rgb(5, 15, 29))
        }
        root.addView(TextView(this).apply { text = "FoxBeam"; textSize = 32f; setTextColor(Color.WHITE) })
        root.addView(TextView(this).apply {
            text = "Nearby sharing • Bluetooth + Wi-Fi"; textSize = 14f
            setTextColor(Color.rgb(120, 195, 220)); setPadding(0, 8, 0, 24)
        })
        status = TextView(this).apply { text = "Ready to discover"; textSize = 16f; setTextColor(Color.CYAN) }
        root.addView(status)
        root.addView(Button(this).apply { text = "Find nearby devices"; setOnClickListener { discover() } })
        root.addView(Button(this).apply {
            text = "Enable floating overlay"
            setOnClickListener {
                if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(this@MainActivity))
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                else Toast.makeText(this@MainActivity, "Overlay permission enabled", Toast.LENGTH_SHORT).show()
            }
        })
        root.addView(TextView(this).apply {
            text = "Prototype: BLE discovery foundation only. Pairing and file transfer are not implemented yet. Overlay requires permission and Android may restrict background popups."
            setTextColor(Color.LTGRAY); textSize = 13f; setPadding(0, 16, 0, 16)
        })
        list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(list)
        setContentView(ScrollView(this).apply { addView(root) })
        askPermissions()
    }

    private fun askPermissions() {
        if (Build.VERSION.SDK_INT >= 31) {
            val missing = arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
                .filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
            if (missing.isNotEmpty()) requestPermissions(missing.toTypedArray(), 7)
        } else if (Build.VERSION.SDK_INT >= 23 &&
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION), 7)
        }
    }

    private fun discover() {
        if (Build.VERSION.SDK_INT >= 31 &&
            (checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) != PackageManager.PERMISSION_GRANTED ||
             checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED)) {
            askPermissions(); return
        }
        val adapter = (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
        if (adapter == null || !adapter.isEnabled) { status.text = "Turn on Bluetooth first"; return }
        val scanner = adapter.bluetoothLeScanner ?: run { status.text = "BLE scanning unavailable"; return }
        if (scanning) return
        seen.clear(); list.removeAllViews(); scanning = true; status.text = "Scanning for nearby BLE devices…"
        try {
            scanner.startScan(callback)
            list.postDelayed({
                if (scanning) {
                    scanner.stopScan(callback); scanning = false
                    status.text = if (seen.isEmpty()) "No devices found. A FoxBeam advertiser is needed." else "Discovery finished"
                }
            }, 12000)
        } catch (_: SecurityException) { scanning = false; status.text = "Bluetooth permission denied" }
    }

    private val callback = object : ScanCallback() {
        override fun onScanResult(type: Int, result: ScanResult) {
            val key = result.device.address
            if (!seen.add(key)) return
            runOnUiThread {
                list.addView(TextView(this@MainActivity).apply {
                    text = "Nearby BLE device • ${result.rssi} dBm"; textSize = 16f
                    setTextColor(Color.WHITE); setPadding(10, 16, 10, 16)
                    setOnClickListener { Toast.makeText(this@MainActivity, "Pairing is planned for the next milestone.", Toast.LENGTH_SHORT).show() }
                })
            }
        }
        override fun onScanFailed(code: Int) { scanning = false; runOnUiThread { status.text = "Scan failed: $code" } }
    }

    override fun onDestroy() {
        try { (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter?.bluetoothLeScanner?.stopScan(callback) } catch (_: Exception) {}
        scanning = false
        super.onDestroy()
    }
}
