package com.devsplitter.app

import android.content.Intent
import android.graphics.Bitmap
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.min

class MainActivity : FlutterActivity() {
    private val channelName = "com.devsplitter.app/media_engine"
    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getVideoInfo" -> handleGetVideoInfo(call, result)
                    "generateThumbnail" -> handleGenerateThumbnail(call, result)
                    "trimVideo" -> handleTrimVideo(call, result)
                    "splitVideo" -> handleSplitVideo(call, result)
                    "openExternalUrl" -> handleOpenExternalUrl(call, result)
                    "getAppVersion" -> handleGetAppVersion(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun handleGetAppVersion(result: MethodChannel.Result) {
        try {
            @Suppress("DEPRECATION")
            val info = packageManager.getPackageInfo(packageName, 0)
            result.success(info.versionName ?: "1.0.0")
        } catch (_: Exception) {
            result.success("1.0.0")
        }
    }

    private fun handleOpenExternalUrl(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")
        if (url.isNullOrEmpty()) {
            result.success(false)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun handleGetVideoInfo(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        if (path.isNullOrEmpty()) {
            result.error("INVALID_ARGS", "Missing path", null)
            return
        }
        executor.execute {
            try {
                val info = readVideoMetadata(path)
                mainHandler.post { result.success(info) }
            } catch (e: Exception) {
                mainHandler.post { result.error("INFO_ERR", e.message, null) }
            }
        }
    }

    private fun handleGenerateThumbnail(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val outputPath = call.argument<String>("outputPath")
        val timeMs = (call.argument<Number>("timeMs")?.toLong()) ?: 500L
        if (path.isNullOrEmpty() || outputPath.isNullOrEmpty()) {
            result.error("INVALID_ARGS", "Missing path or outputPath", null)
            return
        }
        executor.execute {
            val retriever = MediaMetadataRetriever()
            try {
                retriever.setDataSource(path)
                val frame = retriever.getFrameAtTime(
                    timeMs * 1000L,
                    MediaMetadataRetriever.OPTION_CLOSEST_SYNC
                ) ?: retriever.frameAtTime
                if (frame == null) {
                    mainHandler.post {
                        result.error("THUMB_ERR", "Unable to extract video frame", null)
                    }
                    return@execute
                }
                val outFile = File(outputPath)
                outFile.parentFile?.mkdirs()
                FileOutputStream(outFile).use { out ->
                    frame.compress(Bitmap.CompressFormat.JPEG, 85, out)
                }
                frame.recycle()
                mainHandler.post { result.success(outputPath) }
            } catch (e: Exception) {
                mainHandler.post { result.error("THUMB_ERR", e.message, null) }
            } finally {
                retriever.release()
            }
        }
    }

    private fun handleTrimVideo(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val outputPath = call.argument<String>("outputPath")
        val startMs = call.argument<Number>("startMs")?.toLong()
        val endMs = call.argument<Number>("endMs")?.toLong()
        if (path.isNullOrEmpty() || outputPath.isNullOrEmpty() || startMs == null || endMs == null) {
            result.error("INVALID_ARGS", "Missing trim arguments", null)
            return
        }
        executor.execute {
            try {
                val outFile = File(outputPath)
                outFile.parentFile?.mkdirs()
                if (outFile.exists()) outFile.delete()
                muxRange(path, outputPath, startMs * 1000L, endMs * 1000L)
                val stats = readVideoMetadata(outputPath)
                mainHandler.post {
                    result.success(
                        mapOf(
                            "path" to outputPath,
                            "durationMs" to (stats["durationMs"] ?: (endMs - startMs)),
                            "sizeBytes" to (stats["sizeBytes"] ?: outFile.length())
                        )
                    )
                }
            } catch (e: Exception) {
                mainHandler.post { result.error("TRIM_ERR", e.message, null) }
            }
        }
    }

    private fun handleSplitVideo(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val outputDir = call.argument<String>("outputDir")
        val prefix = call.argument<String>("prefix")
        val segmentSeconds = call.argument<Number>("segmentSeconds")?.toInt() ?: 0
        if (path.isNullOrEmpty() || outputDir.isNullOrEmpty() || prefix.isNullOrEmpty() || segmentSeconds <= 0) {
            result.error("INVALID_ARGS", "Missing split arguments", null)
            return
        }
        executor.execute {
            try {
                val meta = readVideoMetadata(path)
                val totalMs = (meta["durationMs"] as? Long) ?: 0L
                if (totalMs <= 0L) {
                    mainHandler.post {
                        result.error("INVALID_VIDEO", "Video duration is zero", null)
                    }
                    return@execute
                }
                val dir = File(outputDir)
                dir.mkdirs()

                val stepMs = segmentSeconds * 1000L
                val segments = mutableListOf<Map<String, Any>>()
                var startMs = 0L
                var index = 1

                while (startMs < totalMs) {
                    val endMs = min(startMs + stepMs, totalMs)
                    if (endMs - startMs < 250L) break
                    val outFile = File(dir, String.format("%s_part%02d.mp4", prefix, index))
                    if (outFile.exists()) outFile.delete()

                    muxRange(path, outFile.absolutePath, startMs * 1000L, endMs * 1000L)
                    val partMeta = readVideoMetadata(outFile.absolutePath)
                    val partDuration = (partMeta["durationMs"] as? Long) ?: (endMs - startMs)
                    segments.add(
                        mapOf(
                            "path" to outFile.absolutePath,
                            "index" to index,
                            "startMs" to startMs,
                            "endMs" to endMs,
                            "durationMs" to if (partDuration > 0L) partDuration else (endMs - startMs),
                            "sizeBytes" to outFile.length()
                        )
                    )
                    startMs = endMs
                    index += 1
                }
                mainHandler.post { result.success(segments) }
            } catch (e: Exception) {
                mainHandler.post { result.error("SPLIT_ERR", e.message, null) }
            }
        }
    }

    private fun readVideoMetadata(path: String): Map<String, Any> {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(path)
            val durationMs = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val rawW = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            val rawH = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            val rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            val (width, height) = if (rotation == 90 || rotation == 270) rawH to rawW else rawW to rawH
            val sizeBytes = File(path).length()
            mapOf(
                "durationMs" to durationMs,
                "width" to width,
                "height" to height,
                "sizeBytes" to sizeBytes,
                "rotation" to rotation
            )
        } finally {
            retriever.release()
        }
    }

    private fun muxRange(sourcePath: String, outputPath: String, startUs: Long, endUs: Long) {
        val extractor = MediaExtractor()
        extractor.setDataSource(sourcePath)

        val retriever = MediaMetadataRetriever()
        val rotation = try {
            retriever.setDataSource(sourcePath)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
        } finally {
            retriever.release()
        }

        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        muxer.setOrientationHint(rotation)

        var muxerStarted = false
        try {
            val trackIndexMap = mutableMapOf<Int, Int>()
            var maxBufferSize = 1024 * 1024
            var hasVideoTrack = false

            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("video/") || mime.startsWith("audio/")) {
                    if (mime.startsWith("video/")) hasVideoTrack = true
                    extractor.selectTrack(i)
                    val dstTrack = muxer.addTrack(format)
                    trackIndexMap[i] = dstTrack
                    if (format.containsKey(MediaFormat.KEY_MAX_INPUT_SIZE)) {
                        maxBufferSize = max(maxBufferSize, format.getInteger(MediaFormat.KEY_MAX_INPUT_SIZE))
                    }
                }
            }

            if (trackIndexMap.isEmpty()) {
                throw IllegalStateException("No audio or video tracks found")
            }

            muxer.start()
            muxerStarted = true

            extractor.seekTo(startUs, if (hasVideoTrack) MediaExtractor.SEEK_TO_PREVIOUS_SYNC else MediaExtractor.SEEK_TO_CLOSEST_SYNC)

            val buffer = ByteBuffer.allocate(maxBufferSize)
            val bufferInfo = MediaCodec.BufferInfo()
            var basePtsUs: Long? = null
            val lastPtsByTrack = mutableMapOf<Int, Long>()

            while (true) {
                val trackIndex = extractor.sampleTrackIndex
                if (trackIndex < 0) break

                val sampleSize = extractor.readSampleData(buffer, 0)
                if (sampleSize < 0) break

                val sampleTimeUs = extractor.sampleTime
                if (sampleTimeUs > endUs) break

                val dstTrack = trackIndexMap[trackIndex]
                if (dstTrack != null) {
                    if (basePtsUs == null) {
                        basePtsUs = sampleTimeUs
                    }
                    val rebasedPts = max(0L, sampleTimeUs - basePtsUs)
                    val prevPts = lastPtsByTrack[dstTrack] ?: 0L
                    val safePts = max(prevPts, rebasedPts)
                    lastPtsByTrack[dstTrack] = safePts
                    val flags = if ((extractor.sampleFlags and MediaExtractor.SAMPLE_FLAG_SYNC) != 0) {
                        MediaCodec.BUFFER_FLAG_KEY_FRAME
                    } else {
                        0
                    }
                    bufferInfo.offset = 0
                    bufferInfo.size = sampleSize
                    bufferInfo.presentationTimeUs = safePts
                    bufferInfo.flags = flags
                    muxer.writeSampleData(dstTrack, buffer, bufferInfo)
                }

                extractor.advance()
            }
        } finally {
            if (muxerStarted) {
                try {
                    muxer.stop()
                } catch (_: Exception) {
                }
            }
            muxer.release()
            extractor.release()
        }
    }
}
