package dev.steenbakker.mobile_scanner

import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.LuminanceSource
import com.google.zxing.MultiFormatReader
import com.google.zxing.ReaderException
import com.google.zxing.Result
import com.google.zxing.client.result.ResultParser
import com.google.zxing.client.result.URIParsedResult
import com.google.zxing.common.HybridBinarizer
import com.google.zxing.multi.qrcode.QRCodeMultiReader
import java.nio.ByteBuffer
import kotlin.math.roundToInt

internal data class FrameRegion(val left: Int, val top: Int, val width: Int, val height: Int)

internal fun scanRegion(
    width: Int,
    height: Int,
    rotation: Int,
    window: List<Float>?,
): FrameRegion? {
    if (window == null) return FrameRegion(0, 0, width, height)
    if (window.size != 4 || window.any { !it.isFinite() }) return null
    val (left, top, right, bottom) = window
    val bounds = when (rotation) {
        90 -> listOf(top, 1f - right, bottom, 1f - left)
        180 -> listOf(1f - right, 1f - bottom, 1f - left, 1f - top)
        270 -> listOf(1f - bottom, left, 1f - top, right)
        else -> window
    }
    val x0 = (bounds[0].coerceIn(0f, 1f) * width).roundToInt()
    val y0 = (bounds[1].coerceIn(0f, 1f) * height).roundToInt()
    val x1 = (bounds[2].coerceIn(0f, 1f) * width).roundToInt()
    val y1 = (bounds[3].coerceIn(0f, 1f) * height).roundToInt()
    return if (x1 > x0 && y1 > y0) FrameRegion(x0, y0, x1 - x0, y1 - y0) else null
}

internal fun readLuma(buffer: ByteBuffer, rowStride: Int, pixelStride: Int, region: FrameRegion): ByteArray {
    val source = buffer.duplicate()
    val start = source.position()
    val pixels = ByteArray(region.width * region.height)
    for (row in 0 until region.height) {
        val rowStart = start + (region.top + row) * rowStride + region.left * pixelStride
        val destination = row * region.width
        if (pixelStride == 1) {
            source.position(rowStart)
            source.get(pixels, destination, region.width)
        } else {
            for (column in 0 until region.width) {
                pixels[destination + column] = source.get(rowStart + column * pixelStride)
            }
        }
    }
    return pixels
}

internal class BarcodeDecoder(formats: List<Int>?) {
    private val supported = mapOf(
        1 to BarcodeFormat.CODE_128,
        2 to BarcodeFormat.CODE_39,
        4 to BarcodeFormat.CODE_93,
        8 to BarcodeFormat.CODABAR,
        16 to BarcodeFormat.DATA_MATRIX,
        32 to BarcodeFormat.EAN_13,
        64 to BarcodeFormat.EAN_8,
        128 to BarcodeFormat.ITF,
        256 to BarcodeFormat.QR_CODE,
        512 to BarcodeFormat.UPC_A,
        1024 to BarcodeFormat.UPC_E,
        2048 to BarcodeFormat.PDF_417,
        4096 to BarcodeFormat.AZTEC,
    )
    private val selected = formats.orEmpty().mapNotNull {
        supported[if (it == 126 || it == 127) 128 else it]
    }.distinct()
    private val qrOnly = selected == listOf(BarcodeFormat.QR_CODE)
    private val hints = buildMap<DecodeHintType, Any> {
        if (selected.isNotEmpty()) put(DecodeHintType.POSSIBLE_FORMATS, selected)
        put(DecodeHintType.TRY_HARDER, true)
    }
    private val reader = MultiFormatReader().apply { setHints(hints) }
    private val qrReader = QRCodeMultiReader()

    fun decode(source: LuminanceSource, invert: Boolean = false): List<Result> {
        val bitmap = BinaryBitmap(HybridBinarizer(if (invert) source.invert() else source))
        return try {
            if (qrOnly) qrReader.decodeMultiple(bitmap, hints).toList() else listOf(reader.decodeWithState(bitmap))
        } catch (_: ReaderException) {
            if (!qrOnly) return emptyList()
            try {
                listOf(reader.decodeWithState(bitmap))
            } catch (_: ReaderException) {
                emptyList()
            }
        } finally {
            reader.reset()
        }
    }

    fun data(result: Result, region: FrameRegion, width: Int, height: Int, rotation: Int): Map<String, Any?> {
        val corners = result.resultPoints.orEmpty().map { point ->
            val x = point.x + region.left
            val y = point.y + region.top
            val (orientedX, orientedY) = when (rotation) {
                90 -> (height - 1 - y) to x
                180 -> (width - 1 - x) to (height - 1 - y)
                270 -> y to (width - 1 - x)
                else -> x to y
            }
            mapOf("x" to orientedX.toDouble(), "y" to orientedY.toDouble())
        }
        val uri = ResultParser.parseResult(result) as? URIParsedResult
        return mapOf(
            "corners" to corners,
            "displayValue" to result.text,
            "format" to (supported.entries.firstOrNull { it.value == result.barcodeFormat }?.key ?: -1),
            "rawBytes" to result.rawBytes,
            "rawValue" to result.text,
            "type" to if (uri == null) 7 else 8,
            "url" to uri?.let { mapOf("title" to it.title, "url" to it.uri) },
        )
    }
}
