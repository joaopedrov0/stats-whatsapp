package com.statswhatsapp.stats_whatsapp

import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import android.os.Build
import android.view.Surface
import java.io.BufferedInputStream
import java.io.File
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Encoder MP4 100% offline via hardware Android (MediaCodec H.264 + AAC + MediaMuxer).
 * Recebe frames RGBA diretamente do Canvas do Flutter e opcionalmente faz mux com áudio WAV/M4A.
 */
class NativeVideoEncoder {
    @Volatile
    var lastStage: String = "idle"
        private set

    private var videoEncoder: MediaCodec? = null
    private var inputSurface: Surface? = null
    private var videoMuxer: MediaMuxer? = null
    private var videoTrackIndex = -1
    private var videoMuxerStarted = false
    private var encodedVideoFrames = 0L
    private var lastVideoPtsUs = -1L

    private var frameBitmap: Bitmap? = null
    private var width = 1080
    private var height = 1920
    private var fps = 30
    private var finalOutputPath = ""
    private var tempVideoPath = ""
    private var audioPath: String? = null

    fun start(
        outputPath: String,
        width: Int,
        height: Int,
        fps: Int,
        audioWavPath: String?,
    ) {
        lastStage = "start:release_previous"
        release()
        this.width = width
        this.height = height
        this.fps = fps.coerceAtLeast(1)
        this.finalOutputPath = outputPath
        this.audioPath = audioWavPath
        this.encodedVideoFrames = 0L
        this.lastVideoPtsUs = -1L

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()

        // Se houver áudio, grava primeiro o vídeo em um temporário e depois faz mux vídeo+áudio.
        this.tempVideoPath = if (!audioWavPath.isNullOrBlank()) {
            File(outFile.parentFile, "${outFile.nameWithoutExtension}_vid_tmp.mp4").absolutePath
        } else {
            outputPath
        }
        File(tempVideoPath).delete()

        lastStage = "start:configure_video_encoder"
        val format = MediaFormat.createVideoFormat(MediaFormat.MIMETYPE_VIDEO_AVC, width, height).apply {
            setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatSurface,
            )
            setInteger(MediaFormat.KEY_BIT_RATE, 7_500_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, this@NativeVideoEncoder.fps)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                // Evita B-frames fora de ordem para manter PTS determinístico e compatibilidade universal
                setInteger(MediaFormat.KEY_MAX_B_FRAMES, 0)
            }
        }

        val encoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_VIDEO_AVC)
        encoder.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        inputSurface = encoder.createInputSurface()
        encoder.start()
        videoEncoder = encoder

        lastStage = "start:create_video_muxer"
        videoMuxer = MediaMuxer(tempVideoPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        videoTrackIndex = -1
        videoMuxerStarted = false
        frameBitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        lastStage = "start:ready"
    }

    fun addFrame(rgbaBytes: ByteArray) {
        val encoder = videoEncoder ?: throw IllegalStateException("Encoder não iniciado")
        val surface = inputSurface ?: throw IllegalStateException("Surface não disponível")
        val bitmap = frameBitmap ?: throw IllegalStateException("Bitmap não disponível")

        lastStage = "addFrame:draw"
        bitmap.copyPixelsFromBuffer(ByteBuffer.wrap(rgbaBytes))
        val canvas = surface.lockCanvas(null)
        try {
            canvas.drawBitmap(bitmap, 0f, 0f, null)
        } finally {
            surface.unlockCanvasAndPost(canvas)
        }
        lastStage = "addFrame:drain"
        drainVideoEncoder(encoder, endOfStream = false)
    }

    fun finish(): String {
        val encoder = videoEncoder ?: throw IllegalStateException("Encoder não iniciado")

        lastStage = "finish:signal_eos"
        encoder.signalEndOfInputStream()

        lastStage = "finish:drain_video_eos"
        drainVideoEncoder(encoder, endOfStream = true)

        lastStage = "finish:stop_video_muxer"
        stopAndReleaseVideoEncoder(throwOnMuxerError = true)

        val srcAudio = audioPath
        if (!srcAudio.isNullOrBlank() && File(srcAudio).exists()) {
            val isM4a = srcAudio.lowercase().endsWith(".m4a") ||
                srcAudio.lowercase().endsWith(".aac")
            val tempAudioPath = if (isM4a) {
                srcAudio
            } else {
                File(
                    File(finalOutputPath).parentFile,
                    "${File(finalOutputPath).nameWithoutExtension}_aud_tmp.m4a",
                ).absolutePath
            }

            try {
                if (!isM4a) {
                    lastStage = "finish:encode_wav_to_aac"
                    encodeWavToAacM4a(srcAudio, tempAudioPath)
                }
                lastStage = "finish:mux_video_and_audio"
                muxVideoAndAudio(tempVideoPath, tempAudioPath, finalOutputPath)
            } finally {
                File(tempVideoPath).delete()
                if (!isM4a) {
                    File(tempAudioPath).delete()
                }
            }
        }

        lastStage = "finish:done"
        return finalOutputPath
    }

    fun cancel() {
        lastStage = "cancel"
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
        val writeInfo = MediaCodec.BufferInfo()
        val timeoutUs = if (endOfStream) 10_000L else 0L
        var eosRetries = 0
        val maxEosRetries = 400 // até ~4s aguardando EOS do hardware

        while (true) {
            val status = encoder.dequeueOutputBuffer(bufferInfo, timeoutUs)
            when {
                status == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                    if (!endOfStream) break
                    eosRetries++
                    if (eosRetries >= maxEosRetries) break
                }
                status == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    if (!videoMuxerStarted) {
                        val muxer = videoMuxer
                            ?: throw IllegalStateException("MediaMuxer de vídeo não disponível")
                        videoTrackIndex = muxer.addTrack(encoder.outputFormat)
                        muxer.start()
                        videoMuxerStarted = true
                    }
                }
                status >= 0 -> {
                    eosRetries = 0
                    val isCodecConfig =
                        (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0
                    val isEos =
                        (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0

                    if (!isCodecConfig && bufferInfo.size > 0 && videoMuxerStarted) {
                        val encodedData = encoder.getOutputBuffer(status)
                        if (encodedData != null) {
                            encodedData.position(bufferInfo.offset)
                            encodedData.limit(bufferInfo.offset + bufferInfo.size)

                            // PTS determinístico baseado no FPS exato (sincronizado com a trilha de áudio)
                            var ptsUs = (encodedVideoFrames * 1_000_000L) / fps
                            if (ptsUs <= lastVideoPtsUs) {
                                ptsUs = lastVideoPtsUs + 1L
                            }
                            lastVideoPtsUs = ptsUs
                            encodedVideoFrames++

                            val cleanFlags =
                                if ((bufferInfo.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME) != 0) {
                                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                                } else {
                                    0
                                }
                            writeInfo.set(bufferInfo.offset, bufferInfo.size, ptsUs, cleanFlags)
                            videoMuxer!!.writeSampleData(videoTrackIndex, encodedData, writeInfo)
                        }
                    }

                    encoder.releaseOutputBuffer(status, false)
                    if (isEos) break
                }
            }
        }
    }

    private data class WavHeader(
        val sampleRate: Int,
        val channelCount: Int,
        val dataOffset: Long,
        val dataLength: Long,
    )

    private fun parseWavHeader(file: File): WavHeader {
        val totalLen = file.length()
        val fallback = WavHeader(
            sampleRate = 44100,
            channelCount = 2,
            dataOffset = if (totalLen > 44L) 44L else 0L,
            dataLength = (totalLen - 44L).coerceAtLeast(0L),
        )
        if (totalLen < 44L) return fallback

        FileInputStream(file).use { fis ->
            val headerBytes = ByteArray(minOf(totalLen, 4096L).toInt())
            val read = fis.read(headerBytes)
            if (read < 44) return fallback

            val bb = ByteBuffer.wrap(headerBytes, 0, read).order(ByteOrder.LITTLE_ENDIAN)
            if (headerBytes[0].toInt() != 'R'.code ||
                headerBytes[1].toInt() != 'I'.code ||
                headerBytes[2].toInt() != 'F'.code ||
                headerBytes[3].toInt() != 'F'.code
            ) {
                return fallback
            }

            var sampleRate = 44100
            var channelCount = 2
            var pos = 12
            while (pos + 8 <= read) {
                val id = String(headerBytes, pos, 4, Charsets.US_ASCII)
                val chunkSize = bb.getInt(pos + 4).toLong() and 0xFFFFFFFFL
                val chunkDataStart = pos + 8
                if (id == "fmt " && chunkDataStart + 16 <= read) {
                    channelCount = (bb.getShort(chunkDataStart + 2).toInt() and 0xFFFF).coerceIn(1, 2)
                    sampleRate = bb.getInt(chunkDataStart + 4).coerceIn(8000, 96000)
                } else if (id == "data") {
                    val safeLen = minOf(chunkSize, (totalLen - chunkDataStart).coerceAtLeast(0L))
                    return WavHeader(
                        sampleRate = sampleRate,
                        channelCount = channelCount,
                        dataOffset = chunkDataStart.toLong(),
                        dataLength = safeLen,
                    )
                }
                val advance = 8 + chunkSize.toInt() + (if (chunkSize % 2L == 1L) 1 else 0)
                if (advance <= 0) break
                pos += advance
            }
        }
        return fallback
    }

    private fun encodeWavToAacM4a(wavPath: String, outputM4aPath: String) {
        val wavFile = File(wavPath)
        val wav = parseWavHeader(wavFile)
        val sampleRate = wav.sampleRate
        val channelCount = wav.channelCount
        val bytesPerFrame = channelCount * 2 // PCM 16-bit
        val aacFrameDurationUs = (1024L * 1_000_000L) / sampleRate

        File(outputM4aPath).delete()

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
        var samplesWritten = 0L
        var lastAudioPtsUs = -1L

        val bufferInfo = MediaCodec.BufferInfo()
        val writeInfo = MediaCodec.BufferInfo()
        val readChunk = ByteArray(8192) // sempre múltiplo de 4 bytes
        var remainingBytes = wav.dataLength
        var totalSamplesFed = 0L
        var inputDone = false
        var outputDone = false
        var eosRetries = 0
        val maxEosRetries = 400

        try {
            BufferedInputStream(FileInputStream(wavFile), 64 * 1024).use { input ->
                var toSkip = wav.dataOffset
                while (toSkip > 0) {
                    val skipped = input.skip(toSkip)
                    if (skipped <= 0) break
                    toSkip -= skipped
                }

                while (!outputDone) {
                    if (!inputDone) {
                        val inIdx = codec.dequeueInputBuffer(5_000L)
                        if (inIdx >= 0) {
                            val inBuf = codec.getInputBuffer(inIdx)
                                ?: throw IllegalStateException("InputBuffer AAC nulo")
                            inBuf.clear()

                            val maxAligned =
                                (minOf(inBuf.capacity(), readChunk.size) / bytesPerFrame) * bytesPerFrame
                            val toRead = minOf(remainingBytes, maxAligned.toLong()).toInt()

                            if (toRead <= 0) {
                                val eosPts = (totalSamplesFed * 1_000_000L) / sampleRate
                                codec.queueInputBuffer(
                                    inIdx,
                                    0,
                                    0,
                                    eosPts,
                                    MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                )
                                inputDone = true
                            } else {
                                val bytesRead = readFully(input, readChunk, toRead)
                                val alignedRead = (bytesRead / bytesPerFrame) * bytesPerFrame
                                if (alignedRead <= 0) {
                                    val eosPts = (totalSamplesFed * 1_000_000L) / sampleRate
                                    codec.queueInputBuffer(
                                        inIdx,
                                        0,
                                        0,
                                        eosPts,
                                        MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                                    )
                                    inputDone = true
                                } else {
                                    inBuf.put(readChunk, 0, alignedRead)
                                    val ptsUs = (totalSamplesFed * 1_000_000L) / sampleRate
                                    codec.queueInputBuffer(inIdx, 0, alignedRead, ptsUs, 0)
                                    remainingBytes -= alignedRead
                                    totalSamplesFed += alignedRead / bytesPerFrame
                                }
                            }
                        }
                    }

                    // Drena todos os buffers AAC disponíveis antes da próxima leitura
                    var drainedAny = false
                    while (true) {
                        val outIdx = codec.dequeueOutputBuffer(
                            bufferInfo,
                            if (inputDone && !drainedAny) 10_000L else 0L,
                        )
                        when {
                            outIdx == MediaCodec.INFO_TRY_AGAIN_LATER -> {
                                if (inputDone && !drainedAny) {
                                    eosRetries++
                                    if (eosRetries >= maxEosRetries) {
                                        outputDone = true
                                    }
                                }
                                break
                            }
                            outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                                drainedAny = true
                                eosRetries = 0
                                if (!muxerStarted) {
                                    trackIndex = muxer.addTrack(codec.outputFormat)
                                    muxer.start()
                                    muxerStarted = true
                                }
                            }
                            outIdx >= 0 -> {
                                drainedAny = true
                                eosRetries = 0
                                val isCodecConfig =
                                    (bufferInfo.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0
                                val isEos =
                                    (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0

                                if (!isCodecConfig && bufferInfo.size > 0 && muxerStarted) {
                                    val outBuf = codec.getOutputBuffer(outIdx)
                                    if (outBuf != null) {
                                        outBuf.position(bufferInfo.offset)
                                        outBuf.limit(bufferInfo.offset + bufferInfo.size)

                                        var ptsUs = bufferInfo.presentationTimeUs
                                        if (ptsUs < 0 || ptsUs <= lastAudioPtsUs) {
                                            ptsUs = if (lastAudioPtsUs < 0) {
                                                0L
                                            } else {
                                                lastAudioPtsUs + aacFrameDurationUs
                                            }
                                        }
                                        lastAudioPtsUs = ptsUs
                                        samplesWritten++

                                        writeInfo.set(bufferInfo.offset, bufferInfo.size, ptsUs, 0)
                                        muxer.writeSampleData(trackIndex, outBuf, writeInfo)
                                    }
                                }

                                codec.releaseOutputBuffer(outIdx, false)
                                if (isEos) {
                                    outputDone = true
                                    break
                                }
                            }
                        }
                    }
                }
            }
        } finally {
            try { codec.stop() } catch (_: Exception) {}
            try { codec.release() } catch (_: Exception) {}
            if (muxerStarted && samplesWritten > 0) {
                try {
                    muxer.stop()
                } catch (_: Exception) {}
            }
            try { muxer.release() } catch (_: Exception) {}
        }
    }

    private fun readFully(input: BufferedInputStream, target: ByteArray, length: Int): Int {
        var total = 0
        while (total < length) {
            val n = input.read(target, total, length - total)
            if (n < 0) break
            total += n
        }
        return total
    }

    private fun muxVideoAndAudio(videoPath: String, audioPath: String, outputPath: String) {
        val videoFile = File(videoPath)
        if (!videoFile.exists() || videoFile.length() == 0L) {
            throw IllegalStateException("Arquivo de vídeo temporário vazio ou ausente ($videoPath)")
        }

        File(outputPath).delete()

        val videoExtractor = MediaExtractor()
        val audioExtractor = MediaExtractor()
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var muxerStarted = false

        try {
            videoExtractor.setDataSource(videoPath)
            var srcVideoTrack = -1
            var videoFormat: MediaFormat? = null
            for (i in 0 until videoExtractor.trackCount) {
                val fmt = videoExtractor.getTrackFormat(i)
                if (fmt.getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true) {
                    srcVideoTrack = i
                    videoFormat = fmt
                    videoExtractor.selectTrack(i)
                    break
                }
            }
            if (srcVideoTrack < 0 || videoFormat == null) {
                throw IllegalStateException(
                    "Nenhuma trilha de vídeo encontrada no temporário (${videoFile.length()} bytes)",
                )
            }

            var srcAudioTrack = -1
            var audioFormat: MediaFormat? = null
            val audioFile = File(audioPath)
            if (audioFile.exists() && audioFile.length() > 0L) {
                try {
                    audioExtractor.setDataSource(audioPath)
                    for (i in 0 until audioExtractor.trackCount) {
                        val fmt = audioExtractor.getTrackFormat(i)
                        if (fmt.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true) {
                            srcAudioTrack = i
                            audioFormat = fmt
                            audioExtractor.selectTrack(i)
                            break
                        }
                    }
                } catch (_: Exception) {
                    // Se o áudio auxiliar falhar ao abrir, continua exportando ao menos o vídeo válido
                    srcAudioTrack = -1
                    audioFormat = null
                }
            }

            val dstVideoTrack = muxer.addTrack(videoFormat)
            val dstAudioTrack = if (srcAudioTrack >= 0 && audioFormat != null) {
                muxer.addTrack(audioFormat)
            } else {
                -1
            }

            var bufSize = 2 * 1024 * 1024 // 2 MB para suportar keyframes 1080×1920 sem overflow
            if (videoFormat.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                bufSize = maxOf(bufSize, videoFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE) + 65536)
            }
            if (audioFormat != null && audioFormat.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                bufSize = maxOf(bufSize, audioFormat.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE) + 65536)
            }
            val buf = ByteBuffer.allocate(bufSize)
            val info = MediaCodec.BufferInfo()

            muxer.start()
            muxerStarted = true

            var lastVidPts = -1L
            var maxVideoPtsUs = 0L
            while (true) {
                buf.clear()
                val size = videoExtractor.readSampleData(buf, 0)
                if (size < 0) break
                var pts = videoExtractor.sampleTime
                if (pts < 0) {
                    videoExtractor.advance()
                    continue
                }
                if (pts <= lastVidPts) {
                    pts = lastVidPts + 1L
                }
                lastVidPts = pts
                if (pts > maxVideoPtsUs) {
                    maxVideoPtsUs = pts
                }
                val rawFlags = videoExtractor.sampleFlags
                val codecFlags = if ((rawFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                    MediaCodec.BUFFER_FLAG_KEY_FRAME
                } else {
                    0
                }
                info.set(0, size, pts, codecFlags)
                muxer.writeSampleData(dstVideoTrack, buf, info)
                videoExtractor.advance()
            }

            if (dstAudioTrack >= 0) {
                var lastAudPts = -1L
                while (true) {
                    buf.clear()
                    val size = audioExtractor.readSampleData(buf, 0)
                    if (size < 0) break
                    var pts = audioExtractor.sampleTime
                    if (pts < 0) {
                        audioExtractor.advance()
                        continue
                    }
                    if (maxVideoPtsUs > 0 && pts > maxVideoPtsUs + 50_000L) break
                    if (pts <= lastAudPts) {
                        pts = lastAudPts + 1L
                    }
                    lastAudPts = pts
                    info.set(0, size, pts, 0)
                    muxer.writeSampleData(dstAudioTrack, buf, info)
                    audioExtractor.advance()
                }
            }

            muxer.stop()
            muxerStarted = false
        } catch (t: Throwable) {
            File(outputPath).delete()
            throw t
        } finally {
            try { videoExtractor.release() } catch (_: Exception) {}
            try { audioExtractor.release() } catch (_: Exception) {}
            if (muxerStarted) {
                try { muxer.stop() } catch (_: Exception) {}
            }
            try { muxer.release() } catch (_: Exception) {}
        }
    }

    private fun stopAndReleaseVideoEncoder(throwOnMuxerError: Boolean) {
        try { videoEncoder?.stop() } catch (_: Exception) {}
        try { videoEncoder?.release() } catch (_: Exception) {}
        videoEncoder = null

        try { inputSurface?.release() } catch (_: Exception) {}
        inputSurface = null

        var muxerError: Throwable? = null
        if (videoMuxerStarted) {
            try {
                videoMuxer?.stop()
            } catch (t: Throwable) {
                muxerError = t
            }
        }
        try { videoMuxer?.release() } catch (_: Exception) {}
        videoMuxer = null
        videoMuxerStarted = false

        frameBitmap?.recycle()
        frameBitmap = null

        if (throwOnMuxerError && muxerError != null) {
            throw muxerError
        }
    }

    fun release() {
        stopAndReleaseVideoEncoder(throwOnMuxerError = false)
    }
}
