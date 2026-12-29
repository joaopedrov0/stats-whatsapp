package com.statswhatsapp.stats_whatsapp

import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.view.Surface
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer

/**
 * Encoder MP4 100% offline via hardware Android (MediaCodec H.264 + AAC + MediaMuxer).
 * Recebe frames RGBA diretamente do Canvas do Flutter e opcionalmente faz mux com um WAV PCM 16-bit.
 */
class NativeVideoEncoder {
    private var videoEncoder: MediaCodec? = null
    private var inputSurface: Surface? = null
    private var videoMuxer: MediaMuxer? = null
    private var videoTrackIndex = -1
    private var videoMuxerStarted = false

    private var frameBitmap: Bitmap? = null
    private var width = 1080
    private var height = 1920
    private var fps = 30
    private var finalOutputPath = ""
    private var tempVideoPath = ""
    private var audioWavPath: String? = null

    fun start(
        outputPath: String,
        width: Int,
        height: Int,
        fps: Int,
        audioWavPath: String?,
    ) {
        release()
        this.width = width
        this.height = height
        this.fps = fps
        this.finalOutputPath = outputPath
        this.audioWavPath = audioWavPath

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()

        // Se houver áudio WAV, grava primeiro o vídeo em um temporário e depois faz mux vídeo+AAC.
        this.tempVideoPath = if (audioWavPath != null) {
            File(outFile.parentFile, "${outFile.nameWithoutExtension}_vid_tmp.mp4").absolutePath
        } else {
            outputPath
        }

        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface,
            )
            setInteger(MediaFormat.KEY_BIT_RATE, 7_500_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }

        val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        inputSurface = encoder.createInputSurface()
        encoder.start()
        videoEncoder = encoder

        videoMuxer = MediaMuxer(tempVideoPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        videoTrackIndex = -1
        videoMuxerStarted = false
        frameBitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    }

    fun addFrame(rgbaBytes: ByteArray) {
        val encoder = videoEncoder ?: throw IllegalStateException("Encoder não iniciado")
        val surface = inputSurface ?: throw IllegalStateException("Surface não disponível")
        val bitmap = frameBitmap ?: throw IllegalStateException("Bitmap não disponível")

        bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rgbaBytes))
        val canvas = surface.lockCanvas(null)
        try {
            canvas.drawBitmap(bitmap, 0f, 0f, null)
        } finally {
            surface.unlockCanvasAndPost(canvas)
        }
        drainVideoEncoder(encoder, endOfStream = false)
    }

    fun finish(): String {
        val encoder = videoEncoder ?: throw IllegalStateException("Encoder não iniciado")
        encoder.signalEndOfInputStream()
        drainVideoEncoder(encoder, endOfStream = true)
        releaseVideoEncoderOnly()

        val wavPath = audioWavPath
        if (wavPath != null && File(wavPath).exists()) {
            val tempAudioPath = File(
                File(finalOutputPath).parentFile,
                "${File(finalOutputPath).nameWithoutExtension}_aud_tmp.m4a",
            ).absolutePath
            try {
                encodeWavToAacM4a(wavPath, tempAudioPath)
                muxVideoAndAudio(tempVideoPath, tempAudioPath, finalOutputPath)
            } finally {
                File(tempVideoPath).delete()
                File(tempAudioPath).delete()
            }
        }
        return finalOutputPath
    }

    fun cancel() {
        release()
        if (tempVideoPath.isNotEmpty() && tempVideoPath != finalOutputPath) {
            File(tempVideoPath).delete()
        }
        if (finalOutputPath.isNotEmpty()) {
            File(finalOutputPath).delete()
        }
    }

    private fun drainVideoEncoder(encoder: MediaCodec, endOfStream: Boolean) {
        val bufferInfo = MediaCodec.BufferInfo()
        val timeoutUs = if (endOfStream) 10_000L else 0L

        while (true) {
            val status = encoder.dequeueOutputBuffer(bufferInfo, timeoutUs)
            when {
                status == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream) break
                }
                status == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    if (!videoMuxerStarted) {
                        videoTrackIndex = videoMuxer!!.addTrack(encoder.outputFormat)
                        videoMuxer!!.start()
                        videoMuxerStarted = true
                    }
                }
                status >= 0 -> {
                    val encodedData = encoder.getOutputBuffer(status)
                    if (encodedData != null && bufferInfo.size > 0 &&
                        (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                        videoMuxerStarted
                    ) {
                        encodedData.position(bufferInfo.offset)
                        encodedData.limit(bufferInfo.offset + bufferInfo.size)
                        videoMuxer!!.writeSampleData(videoTrackIndex, encodedData, bufferInfo)
                    }
                    encoder.releaseOutputBuffer(status, false)
                    if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                        break
                    }
                }
            }
        }
    }

    private fun encodeWavToAacM4a(wavPath: String, outputM4aPath: String) {
        val sampleRate = 44100
        val channelCount = 2
        val wavBytes = FileInputStream(wavPath).use { it.readBytes() }
        val pcmStart = if (wavBytes.size > 44) 44 else 0
        val pcmLength = wavBytes.size - pcmStart

        val format = MediaFormat.createAudioFormat(
            MediaFormat.MIMETYPE_AUDIO_AAC,
            sampleRate,
            channelCount,
        ).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 192_000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16384)
        }

        val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
        codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        codec.start()

        val muxer = MediaMuxer(outputM4aPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var trackIndex = -1
        var muxerStarted = false

        val bufferInfo = MediaCodec.BufferInfo()
        var offset = pcmStart
        var totalSamplesFed = 0L
        var inputDone = false
        var outputDone = false

        try {
            while (!outputDone) {
                if (!inputDone) {
                    val inIdx = codec.dequeueInputBuffer(5_000L)
                    if (inIdx >= 0) {
                        val inBuf = codec.getInputBuffer(inIdx)!!
                        inBuf.clear()
                        val remaining = (pcmStart + pcmLength) - offset
                        if (remaining <= 0) {
                            codec.queueInputBuffer(
                                inIdx,
                                0,
                                0,
                                (totalSamplesFed * 1_000_000L) / sampleRate,
                                MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                            )
                            inputDone = true
                        } else {
                            val chunkSize = minOf(remaining, inBuf.capacity())
                            inBuf.put(wavBytes, offset, chunkSize)
                            val ptsUs = (totalSamplesFed * 1_000_000L) / sampleRate
                            codec.queueInputBuffer(inIdx, 0, chunkSize, ptsUs, 0)
                            offset += chunkSize
                            totalSamplesFed += chunkSize / (channelCount * 2)
                        }
                    }
                }

                val outIdx = codec.dequeueOutputBuffer(bufferInfo, 5_000L)
                when {
                    outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        if (!muxerStarted) {
                            trackIndex = muxer.addTrack(codec.outputFormat)
                            muxer.start()
                            muxerStarted = true
                        }
                    }
                    outIdx >= 0 -> {
                        val outBuf = codec.getOutputBuffer(outIdx)
                        if (outBuf != null && bufferInfo.size > 0 &&
                            (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) == 0 &&
                            muxerStarted
                        ) {
                            outBuf.position(bufferInfo.offset)
                            outBuf.limit(bufferInfo.offset + bufferInfo.size)
                            muxer.writeSampleData(trackIndex, outBuf, bufferInfo)
                        }
                        codec.releaseOutputBuffer(outIdx, false)
                        if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                            outputDone = true
                        }
                    }
                }
            }
        } finally {
            try { codec.stop() } catch (_: Exception) {}
            try { codec.release() } catch (_: Exception) {}
            if (muxerStarted) {
                try { muxer.stop() } catch (_: Exception) {}
            }
            try { muxer.release() } catch (_: Exception) {}
        }
    }

    private fun muxVideoAndAudio(videoPath: String, audioPath: String, outputPath: String) {
        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

        try {
            videoExtractor.setDataSource(videoPath)
            var srcVideoTrack = -1
            for (i in 0 until videoExtractor.trackCount) {
                val fmt = videoExtractor.getTrackFormat(i)
                if (fmt.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true) {
                    srcVideoTrack = i
                    videoExtractor.selectTrack(i)
                    break
                }
            }

            audioExtractor.setDataSource(audioPath)
            var srcAudioTrack = -1
            for (i in 0 until audioExtractor.trackCount) {
                val fmt = audioExtractor.getTrackFormat(i)
                if (fmt.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                    srcAudioTrack = i
                    audioExtractor.selectTrack(i)
                    break
                }
            }

            val dstVideoTrack = muxer.addTrack(videoExtractor.getTrackFormat(srcVideoTrack))
            val dstAudioTrack = if (srcAudioTrack >= 0) {
                muxer.addTrack(audioExtractor.getTrackFormat(srcAudioTrack))
            } else {
                -1
            }
            muxer.start()

            val buf = ByteBuffer.allocate(512 * 1024)
            val info = MediaCodec.BufferInfo()
            var maxVideoPtsUs = 0L

            while (true) {
                val size = videoExtractor.readSampleData(buf, 0)
                if (size < 0) break
                info.offset = 0
                info.size = size
                info.presentationTimeUs = videoExtractor.sampleTime
                info.flags = videoExtractor.sampleFlags
                if (info.presentationTimeUs > maxVideoPtsUs) {
                    maxVideoPtsUs = info.presentationTimeUs
                }
                muxer.writeSampleData(dstVideoTrack, buf, info)
                videoExtractor.advance()
            }

            if (dstAudioTrack >= 0) {
                while (true) {
                    val size = audioExtractor.readSampleData(buf, 0)
                    if (size < 0) break
                    val pts = audioExtractor.sampleTime
                    if (maxVideoPtsUs > 0 && pts > maxVideoPtsUs + 50_000L) break
                    info.offset = 0
                    info.size = size
                    info.presentationTimeUs = pts
                    info.flags = audioExtractor.sampleFlags
                    muxer.writeSampleData(dstAudioTrack, buf, info)
                    audioExtractor.advance()
                }
            }

            muxer.stop()
        } finally {
            try { videoExtractor.release() } catch (_: Exception) {}
            try { audioExtractor.release() } catch (_: Exception) {}
            try { muxer.release() } catch (_: Exception) {}
        }
    }

    private fun releaseVideoEncoderOnly() {
        try { videoEncoder?.stop() } catch (_: Exception) {}
        try { videoEncoder?.release() } catch (_: Exception) {}
        videoEncoder = null

        try { inputSurface?.release() } catch (_: Exception) {}
        inputSurface = null

        if (videoMuxerStarted) {
            try { videoMuxer?.stop() } catch (_: Exception) {}
        }
        try { videoMuxer?.release() } catch (_: Exception) {}
        videoMuxer = null
        videoMuxerStarted = false

        frameBitmap?.recycle()
        frameBitmap = null
    }

    fun release() {
        releaseVideoEncoderOnly()
    }
}
