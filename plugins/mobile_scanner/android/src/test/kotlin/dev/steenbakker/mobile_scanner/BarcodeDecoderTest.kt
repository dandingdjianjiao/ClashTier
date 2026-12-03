package dev.steenbakker.mobile_scanner

import com.google.zxing.BarcodeFormat
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.RGBLuminanceSource
import com.google.zxing.qrcode.QRCodeWriter
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import java.nio.ByteBuffer

class BarcodeDecoderTest {
    @Test
    fun decodesCameraLuminanceAndImportedImage() {
        val text = "https://example.org/profile"
        val size = 160
        val code = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, size, size)
        val pixels = ByteArray(size * size) { index ->
            if (code[index % size, index / size]) 0 else 255.toByte()
        }
        val rgb = IntArray(pixels.size) { index ->
            if (pixels[index] == 0.toByte()) 0xff000000.toInt() else 0xffffffff.toInt()
        }
        val decoder = BarcodeDecoder(listOf(256))
        val camera = decoder.decode(PlanarYUVLuminanceSource(pixels, size, size, 0, 0, size, size, false))
        val image = decoder.decode(RGBLuminanceSource(size, size, rgb))

        assertEquals(listOf(text), camera.map { it.text })
        assertEquals(listOf(text), image.map { it.text })
        assertEquals(8, decoder.data(image.single(), FrameRegion(0, 0, size, size), size, size, 0)["type"])
    }

    @Test
    fun rotatesScanWindowAndReadsPaddedCameraRows() {
        assertEquals(
            FrameRegion(20, 10, 60, 20),
            scanRegion(100, 40, 90, listOf(0.25f, 0.2f, 0.75f, 0.8f)),
        )
        val buffer = ByteBuffer.wrap(byteArrayOf(1, 2, 3, 99, 4, 5, 6, 99))
        assertArrayEquals(
            byteArrayOf(2, 3, 5, 6),
            readLuma(buffer, 4, 1, FrameRegion(1, 0, 2, 2)),
        )
        assertEquals(0, buffer.position())
    }
}
