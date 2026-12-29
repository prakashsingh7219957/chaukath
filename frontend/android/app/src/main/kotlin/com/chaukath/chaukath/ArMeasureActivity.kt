package com.chaukath.chaukath

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.opengl.GLSurfaceView
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import com.google.ar.core.Anchor
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Config
import com.google.ar.core.Frame
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.Locale
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.sqrt

/**
 * Lightweight native ARCore point-to-point room measurement Activity.
 * Zero Sceneform/Filament dependency — renders the live camera feed via a
 * minimal OpenGL ES 2.0 OES shader and uses ARCore hitTest + Depth API to
 * measure real Euclidean distances in feet between tapped room corners.
 */
class ArMeasureActivity : Activity(), GLSurfaceView.Renderer {
    private lateinit var glView: GLSurfaceView
    private lateinit var statusText: TextView
    private lateinit var readingsText: TextView
    private lateinit var doneButton: Button

    private var session: Session? = null
    private var installRequested = false
    private var depthActive = false
    private var cameraTextureId = 0
    private var shaderProgram = 0
    private var pendingTap = false
    private var surfaceWidth = 1
    private var surfaceHeight = 1
    private var displayRotation = 0

    private val anchors = mutableListOf<Anchor>()
    private val segmentFeet = mutableListOf<Float>()

    private val quadCoords = floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f)
    private lateinit var quadBuf: FloatBuffer
    private lateinit var rawTexBuf: FloatBuffer
    private lateinit var texCoordsBuf: FloatBuffer
    private val rawTexCoords = floatArrayOf(0f, 1f, 1f, 1f, 0f, 0f, 1f, 0f)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        quadBuf = ByteBuffer.allocateDirect(quadCoords.size * 4)
            .order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(quadCoords); position(0) }
        rawTexBuf = ByteBuffer.allocateDirect(rawTexCoords.size * 4)
            .order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(rawTexCoords); position(0) }
        texCoordsBuf = ByteBuffer.allocateDirect(rawTexCoords.size * 4)
            .order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(rawTexCoords); position(0) }

        val root = FrameLayout(this)
        glView = GLSurfaceView(this).apply {
            preserveEGLContextOnPause = true
            setEGLContextClientVersion(2)
            setEGLConfigChooser(8, 8, 8, 8, 16, 0)
            setRenderer(this@ArMeasureActivity)
            renderMode = GLSurfaceView.RENDERMODE_CONTINUOUSLY
        }
        root.addView(glView, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.MATCH_PARENT
        ))

        // Center crosshair reticle
        val reticle = TextView(this).apply {
            text = "+"
            textSize = 30f
            setTextColor(0xFFFFFFFF.toInt())
            gravity = Gravity.CENTER
        }
        root.addView(reticle, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER
        ))

        // Top info overlay
        val topBar = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(40, 80, 40, 28)
            setBackgroundColor(0xAA1E1C19.toInt())
        }
        statusText = TextView(this).apply {
            text = "Move phone slowly to detect floor & walls"
            textSize = 15f
            setTextColor(0xFFFFFFFF.toInt())
        }
        readingsText = TextView(this).apply {
            text = "Tap 'Mark Corner' at wall start and end points."
            textSize = 13f
            setTextColor(0xFFDDE7DA.toInt())
            setPadding(0, 8, 0, 0)
        }
        topBar.addView(statusText)
        topBar.addView(readingsText)
        root.addView(topBar, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.TOP
        ))

        // Bottom controls
        val bottomBar = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(24, 24, 24, 56)
            setBackgroundColor(0xAA1E1C19.toInt())
        }
        val markBtn = Button(this).apply {
            text = "Mark Corner"
            setOnClickListener { pendingTap = true }
        }
        val undoBtn = Button(this).apply {
            text = "Undo"
            setOnClickListener { undoLastPoint() }
        }
        doneButton = Button(this).apply {
            text = "Use Dims"
            isEnabled = false
            setOnClickListener { finishWithMeasurements() }
        }
        val cancelBtn = Button(this).apply {
            text = "Close"
            setOnClickListener {
                setResult(RESULT_CANCELED)
                finish()
            }
        }
        bottomBar.addView(markBtn)
        bottomBar.addView(undoBtn)
        bottomBar.addView(doneButton)
        bottomBar.addView(cancelBtn)
        root.addView(bottomBar, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.BOTTOM
        ))

        setContentView(root)
    }

    override fun onResume() {
        super.onResume()
        if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(Manifest.permission.CAMERA), 1001)
            return
        }
        if (session == null) {
            try {
                when (ArCoreApk.getInstance().requestInstall(this, !installRequested)) {
                    ArCoreApk.InstallStatus.INSTALL_REQUESTED -> {
                        installRequested = true
                        return
                    }
                    ArCoreApk.InstallStatus.INSTALLED -> {}
                }
                val s = Session(this)
                val cfg = Config(s).apply {
                    planeFindingMode = Config.PlaneFindingMode.HORIZONTAL_AND_VERTICAL
                    updateMode = Config.UpdateMode.LATEST_CAMERA_IMAGE
                    if (s.isDepthModeSupported(Config.DepthMode.AUTOMATIC)) {
                        depthMode = Config.DepthMode.AUTOMATIC
                        depthActive = true
                    }
                }
                s.configure(cfg)
                session = s
            } catch (exc: Exception) {
                Toast.makeText(
                    this,
                    "ARCore unavailable: ${exc.message ?: "use Guided 4-Wall Capture"}",
                    Toast.LENGTH_LONG
                ).show()
                setResult(RESULT_CANCELED)
                finish()
                return
            }
        }
        try {
            session?.resume()
            glView.onResume()
        } catch (_: Exception) {
            setResult(RESULT_CANCELED)
            finish()
        }
    }

    override fun onPause() {
        super.onPause()
        glView.onPause()
        session?.pause()
    }

    override fun onDestroy() {
        anchors.forEach { runCatching { it.detach() } }
        anchors.clear()
        runCatching { session?.close() }
        session = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 1001 && grantResults.firstOrNull() != PackageManager.PERMISSION_GRANTED) {
            Toast.makeText(this, "Camera permission is required for AR measurement.", Toast.LENGTH_SHORT).show()
            setResult(RESULT_CANCELED)
            finish()
        }
    }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES20.glClearColor(0.1f, 0.1f, 0.1f, 1.0f)
        val tex = IntArray(1)
        GLES20.glGenTextures(1, tex, 0)
        cameraTextureId = tex[0]
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, cameraTextureId)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)

        val vs = """
            attribute vec4 a_Position;
            attribute vec2 a_TexCoord;
            varying vec2 v_TexCoord;
            void main() {
                gl_Position = a_Position;
                v_TexCoord = a_TexCoord;
            }
        """.trimIndent()
        val fs = """
            #extension GL_OES_EGL_image_external : require
            precision mediump float;
            varying vec2 v_TexCoord;
            uniform samplerExternalOES u_Texture;
            void main() {
                gl_FragColor = texture2D(u_Texture, v_TexCoord);
            }
        """.trimIndent()
        shaderProgram = buildProgram(vs, fs)
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        GLES20.glViewport(0, 0, width, height)
        surfaceWidth = width.coerceAtLeast(1)
        surfaceHeight = height.coerceAtLeast(1)
        displayRotation = windowManager.defaultDisplay.rotation
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES20.glClear(GLES20.GL_COLOR_BUFFER_BIT or GLES20.GL_DEPTH_BUFFER_BIT)
        val s = session ?: return
        try {
            s.setDisplayGeometry(displayRotation, surfaceWidth, surfaceHeight)
            s.setCameraTextureName(cameraTextureId)
            val frame = s.update()
            drawBackground(frame)

            val tracking = frame.camera.trackingState == TrackingState.TRACKING
            if (pendingTap && tracking) {
                pendingTap = false
                handleCenterHitTest(frame)
            } else if (pendingTap) {
                pendingTap = false
                runOnUiThread {
                    statusText.text = "Still locating surfaces — pan slowly over textured area."
                }
            } else if (!tracking) {
                runOnUiThread {
                    statusText.text = "Tracking surfaces... move phone side-to-side."
                }
            }
        } catch (_: Throwable) {
            // Skip occasional transient AR frame exceptions
        }
    }

    private fun handleCenterHitTest(frame: Frame) {
        val hits = frame.hitTest(surfaceWidth / 2f, surfaceHeight / 2f)
        val hit = hits.firstOrNull()
        if (hit == null) {
            runOnUiThread {
                statusText.text = "No surface at reticle. Aim slightly closer or add light."
            }
            return
        }
        val anchor = hit.createAnchor()
        anchors.add(anchor)
        if (anchors.size >= 2) {
            val prev = anchors[anchors.size - 2].pose
            val curr = anchor.pose
            val dx = curr.tx() - prev.tx()
            val dy = curr.ty() - prev.ty()
            val dz = curr.tz() - prev.tz()
            val meters = sqrt(dx * dx + dy * dy + dz * dz)
            val feet = meters * 3.28084f
            segmentFeet.add(feet)
        }
        updateReadingsUi()
    }

    private fun undoLastPoint() {
        if (anchors.isNotEmpty()) {
            runCatching { anchors.removeAt(anchors.size - 1).detach() }
        }
        if (segmentFeet.isNotEmpty()) {
            segmentFeet.removeAt(segmentFeet.size - 1)
        }
        updateReadingsUi()
    }

    private fun updateReadingsUi() {
        runOnUiThread {
            val sensorTag = if (depthActive) "Depth API" else "Plane Tracking"
            statusText.text = "$sensorTag · ${anchors.size} corner(s) marked"
            if (segmentFeet.isEmpty()) {
                readingsText.text = "Aim at next corner and tap 'Mark Corner'."
                doneButton.isEnabled = false
            } else {
                val formatted = segmentFeet.mapIndexed { idx, ft ->
                    String.format(Locale.US, "Span %d: %.1f ft", idx + 1, ft)
                }.joinToString("  |  ")
                readingsText.text = formatted
                doneButton.isEnabled = true
            }
        }
    }

    private fun finishWithMeasurements() {
        val lenFt = segmentFeet.getOrNull(0)?.toDouble() ?: 0.0
        val widFt = segmentFeet.getOrNull(1)?.toDouble() ?: 0.0
        val heiFt = segmentFeet.getOrNull(2)?.toDouble() ?: 0.0
        val intent = Intent().apply {
            putExtra("sensorType", if (depthActive) "arcore_depth" else "arcore_plane")
            putExtra("lengthFt", lenFt)
            putExtra("widthFt", widFt)
            putExtra("heightFt", heiFt)
            putExtra("measurementsFt", segmentFeet.toFloatArray())
        }
        setResult(RESULT_OK, intent)
        finish()
    }

    private fun drawBackground(frame: Frame) {
        if (frame.hasDisplayGeometryChanged()) {
            rawTexBuf.position(0)
            texCoordsBuf.position(0)
            frame.transformDisplayUvCoords(rawTexBuf, texCoordsBuf)
        }
        GLES20.glUseProgram(shaderProgram)
        val posHandle = GLES20.glGetAttribLocation(shaderProgram, "a_Position")
        val texHandle = GLES20.glGetAttribLocation(shaderProgram, "a_TexCoord")
        GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, cameraTextureId)
        quadBuf.position(0)
        texCoordsBuf.position(0)
        GLES20.glEnableVertexAttribArray(posHandle)
        GLES20.glVertexAttribPointer(posHandle, 2, GLES20.GL_FLOAT, false, 0, quadBuf)
        GLES20.glEnableVertexAttribArray(texHandle)
        GLES20.glVertexAttribPointer(texHandle, 2, GLES20.GL_FLOAT, false, 0, texCoordsBuf)
        GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
        GLES20.glDisableVertexAttribArray(posHandle)
        GLES20.glDisableVertexAttribArray(texHandle)
    }

    private fun buildProgram(vsSource: String, fsSource: String): Int {
        val vs = GLES20.glCreateShader(GLES20.GL_VERTEX_SHADER).also {
            GLES20.glShaderSource(it, vsSource)
            GLES20.glCompileShader(it)
        }
        val fs = GLES20.glCreateShader(GLES20.GL_FRAGMENT_SHADER).also {
            GLES20.glShaderSource(it, fsSource)
            GLES20.glCompileShader(it)
        }
        return GLES20.glCreateProgram().also {
            GLES20.glAttachShader(it, vs)
            GLES20.glAttachShader(it, fs)
            GLES20.glLinkProgram(it)
        }
    }
}
