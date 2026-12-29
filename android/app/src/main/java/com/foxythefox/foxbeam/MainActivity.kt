package com.foxythefox.foxbeam

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import java.io.DataInputStream
import java.io.DataOutputStream
import java.net.ServerSocket
import java.net.Socket
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.concurrent.Executors

class MainActivity : Activity() {
    private val pool = Executors.newCachedThreadPool()
    private val pickSend = 1001
    private val createReceive = 1002
    private val port = 45454
    private lateinit var status: TextView
    private lateinit var ipInput: EditText
    private var server: ServerSocket? = null
    private var pendingInput: DataInputStream? = null
    private var pendingName = "received-file"
    private var pendingSize = 0L
    private var receiving = false
    private var scanning = false
    private val seen = mutableSetOf<String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.statusBarColor = Color.rgb(5, 15, 29)
        window.navigationBarColor = Color.rgb(5, 15, 29)
        buildUi()
        askBluetoothPermissions()
    }

    private fun buildUi() {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(22, 32, 22, 24)
            setBackgroundColor(Color.rgb(5, 15, 29))
        }
        root.addView(TextView(this).apply {
            text = "FoxBeam"; textSize = 32f; setTextColor(Color.WHITE)
        })
        root.addView(TextView(this).apply {
            text = "Nearby sharing • Bluetooth discovery + Wi-Fi transfer"
            textSize = 14f; setTextColor(Color.rgb(100, 205, 235)); setPadding(0, 6, 0, 20)
        })
        status = TextView(this).apply {
            text = "Connect both phones to the same Wi-Fi network"
            textSize = 15f; setTextColor(Color.CYAN); setPadding(0, 8, 0, 14)
        }
        root.addView(status)
        root.addView(TextView(this).apply {
            text = "YOUR DEVICE"; setTextColor(Color.LTGRAY); textSize = 12f
        })
        root.addView(TextView(this).apply {
            text = "IP address: ${localIp() ?: "Not available"}  •  Port: $port"
            setTextColor(Color.WHITE); textSize = 16f; setPadding(0, 8, 0, 16)
        })
        root.addView(Button(this).apply {
            text = if (receiving) "Stop receiving" else "Start receiving"
            setOnClickListener { if (receiving) stopReceiver() else startReceiver() }
        })
        root.addView(TextView(this).apply {
            text = "SEND TO A DEVICE"; setTextColor(Color.LTGRAY); textSize = 12f; setPadding(0, 20, 0, 4)
        })
        ipInput = EditText(this).apply {
            hint = "Receiver IP address (e.g. 192.168.1.20)"
            setSingleLine(true); setTextColor(Color.WHITE); setHintTextColor(Color.GRAY)
        }
        root.addView(ipInput)
        root.addView(Button(this).apply {
            text = "Choose file and send"; setOnClickListener {
                if (ipInput.text.isNullOrBlank()) {
                    Toast.makeText(this@MainActivity, "Enter the receiving phone's IP address", Toast.LENGTH_SHORT).show()
                } else {
                    val pick = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE); type = "*/*"
                    }
                    startActivityForResult(pick, pickSend)
                }
            }
        })
        root.addView(Button(this).apply {
            text = "Find nearby Bluetooth devices"; setOnClickListener { discoverBle() }
        })
        root.addView(Button(this).apply {
            text = "Enable floating overlay permission"; setOnClickListener {
                if (Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(this@MainActivity))
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                else Toast.makeText(this@MainActivity, "Overlay permission is enabled", Toast.LENGTH_SHORT).show()
            }
        })
        root.addView(Button(this).apply {
            text = "About FoxBeam"
            setOnClickListener { showAbout() }
        })
        root.addView(TextView(this).apply {
            text = "First Android milestone: file transfer works over the same Wi-Fi network using the receiver IP. Bluetooth discovery is a separate prototype and does not yet automatically pair devices. Keep receiving enabled on the other phone. Only accept files from people you trust."
            setTextColor(Color.LTGRAY); textSize = 13f; setPadding(0, 18, 0, 8)
        })
        setContentView(ScrollView(this).apply { addView(root) })
    }

    private fun showAbout() {
        AlertDialog.Builder(this)
            .setTitle("About FoxBeam")
            .setMessage(
                "FoxBeam\n\n" +
                "Nearby sharing for Android.\n\n" +
                "Version: 0.1.0 Alpha\n" +
                "Platform: Android 7.0 and newer\n\n" +
                "Discover nearby devices with Bluetooth and transfer files over a local Wi-Fi network. " +
                "Cross-platform sharing, automatic pairing, and the floating interface are still in development.\n\n" +
                "Made by Foxy The Fox."
            )
            .setPositiveButton("OK", null)
            .show()
    }

    private fun localIp(): String? = try {
        NetworkInterface.getNetworkInterfaces().toList()
            .flatMap { it.inetAddresses.toList() }
            .firstOrNull { !it.isLoopbackAddress && it is Inet4Address }?.hostAddress
    } catch (_: Exception) { null }

    private fun startReceiver() {
        if (receiving) return
        pool.execute {
            try {
                server = ServerSocket(port)
                receiving = true
                runOnUiThread { status.text = "Receiving is ON • IP ${localIp() ?: "unknown"} • port $port" }
                while (receiving) {
                    val socket = server?.accept() ?: break
                    pool.execute { handleIncoming(socket) }
                }
            } catch (e: Exception) {
                runOnUiThread { status.text = "Receiver stopped: ${e.message}" }
            } finally { receiving = false }
        }
    }

    private fun stopReceiver() {
        receiving = false
        try { server?.close() } catch (_: Exception) {}
        status.text = "Receiver is off"
    }

    private fun handleIncoming(socket: Socket) {
        try {
            socket.soTimeout = 60_000
            val input = DataInputStream(socket.getInputStream())
            val rawName = input.readUTF().substringAfterLast('/').substringAfterLast('\\')
            val size = input.readLong()
            if (size < 0 || size > 1024L * 1024L * 1024L) throw IllegalArgumentException("Invalid file size")
            runOnUiThread {
                AlertDialog.Builder(this)
                    .setTitle("Incoming file")
                    .setMessage("$rawName\n${size} bytes\n\nAccept this file?")
                    .setNegativeButton("Decline") { _, _ -> try { socket.close() } catch (_: Exception) {} }
                    .setPositiveButton("Accept") { _, _ ->
                        pendingInput = input
                        pendingName = rawName.ifBlank { "received-file" }
                        pendingSize = size
                        val create = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE); type = "*/*"
                            putExtra(Intent.EXTRA_TITLE, pendingName)
                        }
                        startActivityForResult(create, createReceive)
                    }.setOnCancelListener { try { socket.close() } catch (_: Exception) {} }
                    .show()
            }
        } catch (e: Exception) {
            try { socket.close() } catch (_: Exception) {}
            runOnUiThread { status.text = "Incoming transfer error: ${e.message}" }
        }
    }

    private fun sendFile(uri: Uri) {
        val host = ipInput.text.toString().trim()
        pool.execute {
            try {
                val resolver = contentResolver
                val name = resolver.query(uri, null, null, null, null)?.use { c ->
                    val idx = c.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                    if (c.moveToFirst() && idx >= 0) c.getString(idx) else "file"
                } ?: "file"
                val size = resolver.openAssetFileDescriptor(uri, "r")?.length ?: -1L
                if (size < 0) throw IllegalStateException("Could not determine file size")
                Socket(host, port).use { socket ->
                    socket.soTimeout = 60_000
                    val out = DataOutputStream(socket.getOutputStream())
                    out.writeUTF(name.take(240)); out.writeLong(size)
                    resolver.openInputStream(uri).use { input ->
                        requireNotNull(input) { "Cannot open selected file" }.copyTo(out)
                    }
                    out.flush()
                }
                runOnUiThread { status.text = "Sent $name successfully" }
            } catch (e: Exception) {
                runOnUiThread { status.text = "Send failed: ${e.message}" }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (resultCode != RESULT_OK || data?.data == null) return
        if (requestCode == pickSend) sendFile(data.data!!)
        if (requestCode == createReceive) {
            val uri = data.data!!
            val input = pendingInput
            if (input == null) { status.text = "No pending incoming file"; return }
            pool.execute {
                try {
                    contentResolver.openOutputStream(uri).use { output ->
                        requireNotNull(output) { "Cannot create destination" }
                        val buffer = ByteArray(64 * 1024)
                        var remaining = pendingSize
                        while (remaining > 0) {
                            val count = input.read(buffer, 0, minOf(buffer.size.toLong(), remaining).toInt())
                            if (count < 0) throw IllegalStateException("Connection ended early")
                            output.write(buffer, 0, count); remaining -= count
                        }
                    }
                    runOnUiThread { status.text = "Received $pendingName successfully" }
                } catch (e: Exception) {
                    runOnUiThread { status.text = "Receive failed: ${e.message}" }
                } finally { try { input.close() } catch (_: Exception) {}; pendingInput = null }
            }
        }
    }

    private fun askBluetoothPermissions() {
        if (Build.VERSION.SDK_INT >= 31) {
            val missing = arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
                .filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
            if (missing.isNotEmpty()) requestPermissions(missing.toTypedArray(), 7)
        } else if (Build.VERSION.SDK_INT >= 23 &&
            checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION), 7)
        }
    }

    private fun discoverBle() {
        if (Build.VERSION.SDK_INT >= 31 &&
            (checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN) != PackageManager.PERMISSION_GRANTED ||
             checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED)) {
            askBluetoothPermissions(); return
        }
        val adapter = (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
        if (adapter == null || !adapter.isEnabled) { status.text = "Turn on Bluetooth first"; return }
        val scanner = adapter.bluetoothLeScanner ?: run { status.text = "BLE scanning unavailable"; return }
        if (scanning) return
        seen.clear(); scanning = true; status.text = "Scanning nearby BLE devices…"
        try {
            scanner.startScan(scanCallback)
            window.decorView.postDelayed({
                if (scanning) {
                    scanner.stopScan(scanCallback); scanning = false
                    status.text = "Bluetooth scan complete • ${seen.size} devices found"
                }
            }, 10_000)
        } catch (_: SecurityException) { scanning = false; status.text = "Bluetooth permission denied" }
    }

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(type: Int, result: ScanResult) {
            if (seen.add(result.device.address)) runOnUiThread {
                Toast.makeText(this@MainActivity, "Nearby Bluetooth device detected", Toast.LENGTH_SHORT).show()
            }
        }
        override fun onScanFailed(code: Int) { scanning = false; runOnUiThread { status.text = "BLE scan failed: $code" } }
    }

    override fun onDestroy() {
        stopReceiver()
        try { (getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter?.bluetoothLeScanner?.stopScan(scanCallback) } catch (_: Exception) {}
        pool.shutdownNow()
        super.onDestroy()
    }
}
