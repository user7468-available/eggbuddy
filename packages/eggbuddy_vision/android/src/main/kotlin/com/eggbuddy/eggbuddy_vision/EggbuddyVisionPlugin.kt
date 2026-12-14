package com.eggbuddy.eggbuddy_vision

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageFormat
import android.graphics.Matrix
import android.graphics.Rect
import android.graphics.YuvImage
import android.os.Handler
import android.os.Looper
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.MPImage
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.facelandmarker.FaceLandmarker
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Runs MediaPipe Pose (33), Hand (21 x 2) and Face (478 + blendshapes)
 * landmarkers on camera frames (NV21) or JPEGs (ESP32-CAM).
 *
 * All work happens on one background thread; results are posted back on the
 * main thread. Landmarks are normalised to the upright image.
 */
class EggbuddyVisionPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private val worker: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    private var pose: PoseLandmarker? = null
    private var hands: HandLandmarker? = null
    private var face: FaceLandmarker? = null
    private var lastTimestamp = -1L

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "eggbuddy/vision")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        worker.execute { closeAll() }
        worker.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "init" -> run(result) { init(call); null }
            "detect" -> run(result) { detect(call) }
            "close" -> run(result) { closeAll(); null }
            else -> result.notImplemented()
        }
    }

    private fun run(result: MethodChannel.Result, block: () -> Any?) {
        worker.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: Throwable) {
                main.post { result.error("vision_failed", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun modelPath(asset: String): String =
        FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)

    private fun base(asset: String): BaseOptions =
        BaseOptions.builder().setModelAssetPath(modelPath(asset)).build()

    private fun init(call: MethodCall) {
        if (pose == null) {
            pose = PoseLandmarker.createFromOptions(
                context,
                PoseLandmarker.PoseLandmarkerOptions.builder()
                    .setBaseOptions(base(call.argument<String>("pose")!!))
                    .setRunningMode(RunningMode.VIDEO)
                    .setNumPoses(1)
                    .build()
            )
        }
        if (hands == null) {
            hands = HandLandmarker.createFromOptions(
                context,
                HandLandmarker.HandLandmarkerOptions.builder()
                    .setBaseOptions(base(call.argument<String>("hands")!!))
                    .setRunningMode(RunningMode.VIDEO)
                    .setNumHands(2)
                    .build()
            )
        }
        if (face == null) {
            face = FaceLandmarker.createFromOptions(
                context,
                FaceLandmarker.FaceLandmarkerOptions.builder()
                    .setBaseOptions(base(call.argument<String>("face")!!))
                    .setRunningMode(RunningMode.VIDEO)
                    .setNumFaces(1)
                    .setOutputFaceBlendshapes(true)
                    .build()
            )
        }
    }

    private fun closeAll() {
        pose?.close(); pose = null
        hands?.close(); hands = null
        face?.close(); face = null
    }

    /** Builds an upright bitmap from NV21 or JPEG bytes. */
    private fun bitmap(call: MethodCall): Bitmap {
        val bytes = call.argument<ByteArray>("bytes") ?: throw IllegalArgumentException("bytes missing")
        val decoded: Bitmap? = when (call.argument<String>("format")) {
            "nv21" -> {
                val w = call.argument<Int>("width") ?: 0
                val h = call.argument<Int>("height") ?: 0
                val stride = (call.argument<Int>("bytesPerRow") ?: 0).let { if (it > 0) it else w }
                val yuv = YuvImage(bytes, ImageFormat.NV21, w, h, intArrayOf(stride, stride))
                val out = ByteArrayOutputStream()
                yuv.compressToJpeg(Rect(0, 0, w, h), 85, out)
                val jpeg = out.toByteArray()
                BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size)
            }
            "jpeg" -> BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            else -> throw IllegalArgumentException("unsupported format")
        }
        val bmp = decoded ?: throw IllegalArgumentException("could not decode image")
        val rotation = call.argument<Int>("rotation") ?: 0
        if (rotation % 360 == 0) return bmp
        val m = Matrix().apply { postRotate(rotation.toFloat()) }
        return Bitmap.createBitmap(bmp, 0, 0, bmp.width, bmp.height, m, true)
    }

    private fun detect(call: MethodCall): Map<String, Any?> {
        val image: MPImage = BitmapImageBuilder(bitmap(call)).build()
        // VIDEO mode needs strictly increasing timestamps.
        val requested = (call.argument<Number>("timestampMs") ?: 0).toLong()
        val ts = if (requested <= lastTimestamp) lastTimestamp + 1 else requested
        lastTimestamp = ts

        val out = HashMap<String, Any?>()

        val p = pose
        if (call.argument<Boolean>("pose") != false && p != null) {
            val lms = p.detectForVideo(image, ts).landmarks().firstOrNull()
            if (lms != null) {
                val arr = FloatArray(lms.size * 4)
                lms.forEachIndexed { i, lm ->
                    arr[i * 4] = lm.x()
                    arr[i * 4 + 1] = lm.y()
                    arr[i * 4 + 2] = lm.z()
                    arr[i * 4 + 3] = lm.visibility().orElse(0f)
                }
                out["pose"] = arr
            }
        }

        val h = hands
        if (call.argument<Boolean>("hands") != false && h != null) {
            val r = h.detectForVideo(image, ts)
            val list = ArrayList<Map<String, Any?>>()
            r.landmarks().forEachIndexed { i, lms ->
                val arr = FloatArray(lms.size * 3)
                lms.forEachIndexed { j, lm ->
                    arr[j * 3] = lm.x()
                    arr[j * 3 + 1] = lm.y()
                    arr[j * 3 + 2] = lm.z()
                }
                val cat = r.handedness().getOrNull(i)?.firstOrNull()
                list.add(
                    mapOf(
                        "label" to (cat?.categoryName() ?: ""),
                        "score" to (cat?.score() ?: 0f).toDouble(),
                        "points" to arr,
                    )
                )
            }
            out["hands"] = list
            out["handsRan"] = true
        }

        val f = face
        if (call.argument<Boolean>("face") != false && f != null) {
            val r = f.detectForVideo(image, ts)
            val lms = r.faceLandmarks().firstOrNull()
            if (lms != null) {
                val arr = FloatArray(lms.size * 3)
                lms.forEachIndexed { j, lm ->
                    arr[j * 3] = lm.x()
                    arr[j * 3 + 1] = lm.y()
                    arr[j * 3 + 2] = lm.z()
                }
                val blend = HashMap<String, Double>()
                r.faceBlendshapes().orElse(null)?.firstOrNull()?.forEach { c ->
                    blend[c.categoryName()] = c.score().toDouble()
                }
                out["face"] = mapOf("points" to arr, "blendshapes" to blend)
            }
            out["faceRan"] = true
        }
        return out
    }
}
