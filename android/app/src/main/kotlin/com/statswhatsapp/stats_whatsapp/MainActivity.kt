package com.statswhatsapp.stats_whatsapp

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val channelName = "com.statswhatsapp/video_encoder"
    private val encoder = NativeVideoEncoder()
    private val executor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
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
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("START_ERROR", e.message, null)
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
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("FRAME_ERROR", e.message, null)
                                }
                            }
                        }
                    }
                    "finish" -> {
                        executor.execute {
                            try {
                                val path = encoder.finish()
                                runOnUiThread { result.success(path) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("FINISH_ERROR", e.message, null)
                                }
                            }
                        }
                    }
                    "cancel" -> {
                        executor.execute {
                            encoder.cancel()
                            runOnUiThread { result.success(true) }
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
