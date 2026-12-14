package com.qcxflora.flora_phone

import android.content.Context
import android.graphics.SurfaceTexture
import android.view.Surface
import android.view.TextureView
import android.view.View
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/**
 * Display-only platform view for the keep-alive service's local MediaPlayer.
 * The surface is attached on availability and detached when the view goes away;
 * neither path stops or releases the player.
 */
internal class VideoViewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView =
        VideoSurfaceView(context)

}

private class VideoSurfaceView(context: Context) : PlatformView,
    TextureView.SurfaceTextureListener {
    private val textureView = TextureView(context).apply {
        surfaceTextureListener = this@VideoSurfaceView
    }
    private var displaySurface: Surface? = null

    override fun getView(): View = textureView

    override fun onSurfaceTextureAvailable(surfaceTexture: SurfaceTexture, width: Int, height: Int) {
        detachSurface()
        val surface = Surface(surfaceTexture)
        try {
            PairingKeepAliveService.attachVideoSurface(surface)
            displaySurface = surface
        } catch (_: RuntimeException) {
            surface.release()
        }
    }

    override fun onSurfaceTextureSizeChanged(surfaceTexture: SurfaceTexture, width: Int, height: Int) = Unit

    override fun onSurfaceTextureDestroyed(surfaceTexture: SurfaceTexture): Boolean {
        detachSurface()
        return true
    }

    override fun onSurfaceTextureUpdated(surfaceTexture: SurfaceTexture) = Unit

    private fun detachSurface() {
        val surface = displaySurface ?: return
        displaySurface = null
        try {
            PairingKeepAliveService.detachVideoSurface(surface)
        } finally {
            surface.release()
        }
    }

    override fun dispose() {
        textureView.surfaceTextureListener = null
        detachSurface()
    }
}
