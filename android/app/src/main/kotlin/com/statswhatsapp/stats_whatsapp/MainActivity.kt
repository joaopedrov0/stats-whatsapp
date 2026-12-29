package com.statswhatsapp.stats_whatsapp

import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val encoderChannelName = "com.statswhatsapp/video_encoder"
    private val updaterChannelName = "com.statswhatsapp/app_updater"
    private val encoder = NativeVideoEncoder()
    private val executor = Executors.newSingleThreadExecutor()

    private fun formatError(t: Throwable): String {
        val msg = t.message?.takeIf { it.isNotBlank() } ?: "sem detalhes"
        return "${t.javaClass.simpleName} [${encoder.lastStage}]: $msg"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, encoderChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        val outputPath = call.argument<String>("outputPath")
                        val width = call.argument<Int>("width") ?: 1080
                        val height = call.argument<Int>("height") ?: 1920
                        val fps = call.argument<Int>("fps") ?: 30
                        val audioWavPath = call.argument<String>("audioWavPath")
                        if (outputPath == null) {
                            result.error("INVALID_ARGS", "outputPath é obrigatório", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                encoder.start(outputPath, width, height, fps, audioWavPath)
                                runOnUiThread { result.success(true) }
                            } catch (t: Throwable) {
                                runOnUiThread {
                                    result.error(
                                        "START_ERROR",
                                        formatError(t),
                                        t.stackTraceToString().take(1500),
                                    )
                                }
                            }
                        }
                    }
                    "addFrame" -> {
                        val bytes = call.argument<ByteArray>("rgbaBytes")
                        if (bytes == null) {
                            result.error("INVALID_ARGS", "rgbaBytes é obrigatório", null)
                            return@setMethodCallHandler
                        }
                        executor.execute {
                            try {
                                encoder.addFrame(bytes)
                                runOnUiThread { result.success(true) }
                            } catch (t: Throwable) {
                                runOnUiThread {
                                    result.error(
                                        "FRAME_ERROR",
                                        formatError(t),
                                        t.stackTraceToString().take(1500),
                                    )
                                }
                            }
                        }
                    }
                    "finish" -> {
                        executor.execute {
                            try {
                                val path = encoder.finish()
                                runOnUiThread { result.success(path) }
                            } catch (t: Throwable) {
                                runOnUiThread {
                                    result.error(
                                        "FINISH_ERROR",
                                        formatError(t),
                                        t.stackTraceToString().take(1500),
                                    )
                                }
                            }
                        }
                    }
                    "cancel" -> {
                        executor.execute {
                            try {
                                encoder.cancel()
                            } catch (_: Throwable) {}
                            runOnUiThread { result.success(true) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "installApk" -> {
                        val apkPath = call.argument<String>("apkPath")
                        if (apkPath.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "apkPath é obrigatório", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val file = File(apkPath)
                            if (!file.exists()) {
                                result.error("FILE_NOT_FOUND", "APK não encontrado", null)
                                return@setMethodCallHandler
                            }
                            val apkUri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file,
                            )
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(apkUri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (t: Throwable) {
                            result.error(
                                "INSTALL_ERROR",
                                "${t.javaClass.simpleName}: ${t.message ?: "sem detalhes"}",
                                t.stackTraceToString().take(1500),
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        encoder.release()
        executor.shutdown()
        super.onDestroy()
    }
}
