package com.example.gowesspeed

import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val MUSIC_CHANNEL = "com.example.gowesspeed/local_music"
        private val AUDIO_EXTENSIONS = setOf(
            "mp3", "m4a", "aac", "wav", "ogg", "flac", "opus", "wma"
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, MUSIC_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "listAudioFiles" -> {
                        val treeUriString = call.argument<String>("treeUri")
                        if (treeUriString.isNullOrBlank()) {
                            result.error("INVALID_URI", "URI folder kosong.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val tracks = listAudioFilesFromTree(treeUriString)
                            result.success(tracks)
                        } catch (e: SecurityException) {
                            result.error(
                                "PERMISSION_DENIED",
                                "Izin folder sudah dicabut. Silakan pilih ulang folder lagu.",
                                e.message
                            )
                        } catch (e: Exception) {
                            result.error(
                                "SCAN_ERROR",
                                "Gagal membaca isi folder: ${e.message}",
                                null
                            )
                        }
                    }

                    "copyAudioToTempFile" -> {
                        val uriString = call.argument<String>("uri")
                        val fileName = call.argument<String>("fileName") ?: "shared_audio.mp3"
                        if (uriString.isNullOrBlank()) {
                            result.error("INVALID_URI", "URI file audio kosong.", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val tempPath = copyAudioToTempFile(uriString, fileName)
                            result.success(tempPath)
                        } catch (e: Exception) {
                            result.error(
                                "COPY_ERROR",
                                "Gagal menyiapkan file audio untuk diunggah: ${e.message}",
                                null
                            )
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun copyAudioToTempFile(uriString: String, rawFileName: String): String {
        val uri = Uri.parse(uriString)
        val safeName = rawFileName.replace(Regex("[^a-zA-Z0-9._-]+"), "_")
        val targetDir = File(cacheDir, "shared_music")
        if (!targetDir.exists()) {
            targetDir.mkdirs()
        }
        val targetFile = File(targetDir, safeName)
        contentResolver.openInputStream(uri)?.use { input ->
            targetFile.outputStream().use { output ->
                input.copyTo(output, bufferSize = 65536)
            }
        } ?: throw IllegalStateException("Tidak dapat membuka aliran file audio.")
        return targetFile.absolutePath
    }

    private fun listAudioFilesFromTree(treeUriString: String): List<Map<String, Any>> {
        val treeUri = Uri.parse(treeUriString)

        // Pastikan izin baca folder tetap tersimpan setelah aplikasi ditutup.
        try {
            contentResolver.takePersistableUriPermission(
                treeUri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (_: SecurityException) {
            // Sebagian provider tidak mendukung persistable permission; tetap lanjut baca.
        }

        val docId = DocumentsContract.getTreeDocumentId(treeUri)
        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)

        val projection = arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE,
            DocumentsContract.Document.COLUMN_SIZE
        )

        val results = mutableListOf<Map<String, Any>>()

        contentResolver.query(childrenUri, projection, null, null, null)?.use { cursor ->
            val idIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DOCUMENT_ID)
            val nameIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_DISPLAY_NAME)
            val mimeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_MIME_TYPE)
            val sizeIdx = cursor.getColumnIndex(DocumentsContract.Document.COLUMN_SIZE)

            while (cursor.moveToNext()) {
                val childDocId = if (idIdx >= 0) cursor.getString(idIdx) else null
                val name = if (nameIdx >= 0) cursor.getString(nameIdx) else null
                val mime = if (mimeIdx >= 0) cursor.getString(mimeIdx) else ""
                val size = if (sizeIdx >= 0 && !cursor.isNull(sizeIdx)) cursor.getLong(sizeIdx) else 0L

                if (childDocId.isNullOrBlank() || name.isNullOrBlank()) continue
                if (mime == DocumentsContract.Document.MIME_TYPE_DIR) continue

                val ext = name.substringAfterLast('.', "").lowercase()
                val isAudio = mime.startsWith("audio/") || AUDIO_EXTENSIONS.contains(ext)
                if (!isAudio) continue

                val fileUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, childDocId)
                results.add(
                    mapOf(
                        "uri" to fileUri.toString(),
                        "name" to name,
                        "sizeBytes" to size,
                        "extension" to if (ext.isEmpty()) "AUDIO" else ext.uppercase()
                    )
                )
            }
        }

        return results
    }
}
