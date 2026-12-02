package br.com.lumina.lumina_ocr

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * OCR no aparelho com ML Kit (modelo latino embutido no APK, sem rede).
 *
 * Canal `lumina/ocr`, método `recognize` com `{path}`. Devolve PALAVRAS
 * (`Text.Element`) como mapas `{text, left, top, right, bottom, confidence}`,
 * normalizados 0..1 com origem no canto superior esquerdo da imagem já
 * endireitada pela orientação EXIF.
 */
class LuminaOcrPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private var channel: MethodChannel? = null
    private var context: Context? = null
    private var executor: ExecutorService? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        executor = Executors.newSingleThreadExecutor()
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        executor?.shutdown()
        executor = null
        context = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "recognize") {
            result.notImplemented()
            return
        }
        val path = call.argument<String>("path")
        val ctx = context
        val exec = executor
        if (path.isNullOrEmpty() || ctx == null || exec == null) {
            result.error("bad_args", "Parâmetro 'path' ausente.", null)
            return
        }
        // Decodificar a foto (12 MP) e rodar o modelo fora da thread principal.
        exec.execute { recognize(ctx, path, exec, result) }
    }

    private fun recognize(
        ctx: Context,
        path: String,
        exec: ExecutorService,
        result: MethodChannel.Result,
    ) {
        val file = File(path)
        if (!file.canRead()) {
            reply { result.error("not_found", "Arquivo não encontrado ou sem permissão.", null) }
            return
        }
        val image = try {
            // fromFilePath lê a orientação EXIF; as caixas saem no espaço da
            // imagem endireitada.
            InputImage.fromFilePath(ctx, Uri.fromFile(file))
        } catch (e: Exception) {
            reply { result.error("unreadable_image", "Formato de imagem não suportado.", null) }
            return
        }
        // Se a rotação não foi aplicada aos pixels, largura/altura trocam.
        val rotated = image.rotationDegrees % 180 != 0
        val width = (if (rotated) image.height else image.width).toDouble()
        val height = (if (rotated) image.width else image.height).toDouble()
        if (width <= 0 || height <= 0) {
            reply { result.error("unreadable_image", "Imagem vazia.", null) }
            return
        }

        val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
        recognizer.process(image)
            .addOnSuccessListener(exec) { text ->
                val out = ArrayList<Map<String, Any>>()
                for (block in text.textBlocks) {
                    for (line in block.lines) {
                        for (element in line.elements) {
                            val box = element.boundingBox ?: continue
                            val value = element.text.trim()
                            if (value.isEmpty()) continue
                            val conf = element.confidence.toDouble()
                            out.add(
                                mapOf(
                                    "text" to value,
                                    "left" to clamp(box.left / width),
                                    "top" to clamp(box.top / height),
                                    "right" to clamp(box.right / width),
                                    "bottom" to clamp(box.bottom / height),
                                    // 0 quando o modelo não informa: trata como 1.
                                    "confidence" to if (conf > 0.0) clamp(conf) else 1.0,
                                ),
                            )
                        }
                    }
                }
                reply { result.success(out) }
            }
            .addOnFailureListener(exec) { e ->
                reply { result.error("ocr_failed", e.message ?: "Falha no reconhecimento.", null) }
            }
            .addOnCompleteListener(exec) { recognizer.close() }
    }

    private fun reply(block: () -> Unit) {
        mainHandler.post(block)
    }

    private fun clamp(v: Double): Double = v.coerceIn(0.0, 1.0)

    companion object {
        const val CHANNEL = "lumina/ocr"
    }
}
