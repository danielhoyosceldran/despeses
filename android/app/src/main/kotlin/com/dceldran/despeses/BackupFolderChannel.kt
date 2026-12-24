package com.dceldran.despeses

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/**
 * Access to a folder the user picks with the system picker (Storage Access
 * Framework). It lives outside the app's storage, so its files survive an
 * uninstall. The Dart side is `lib/domain/backup/backup_folder.dart`.
 */
class BackupFolderChannel(private val activity: Activity, messenger: BinaryMessenger) :
    MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, "com.dceldran.despeses/backup_folder")
    private val io = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val resolver = activity.applicationContext.contentResolver
    private var pendingPick: MethodChannel.Result? = null

    init {
        channel.setMethodCallHandler(this)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        pendingPick?.success(null)
        pendingPick = null
        io.shutdown()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(result)
            "list" -> run(result) { list(tree(call)) }
            "write" -> run(result) {
                write(tree(call), File(call.argument<String>("source")!!), call.argument<String>("name")!!)
            }
            "read" -> run(result) {
                read(document(call), File(call.argument<String>("target")!!))
                null
            }
            "delete" -> run(result) {
                if (!DocumentsContract.deleteDocument(resolver, document(call))) {
                    throw IOException("The document could not be deleted")
                }
                null
            }
            "release" -> run(result) {
                resolver.releasePersistableUriPermission(tree(call), PERMISSIONS)
                null
            }
            else -> result.notImplemented()
        }
    }

    private fun tree(call: MethodCall): Uri = Uri.parse(call.argument<String>("folder")!!)

    private fun document(call: MethodCall): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree(call), call.argument<String>("id")!!)

    /** Runs [block] off the main thread; any failure becomes a PlatformException in Dart. */
    private fun run(result: MethodChannel.Result, block: () -> Any?) {
        io.execute {
            try {
                val value = block()
                main.post { result.success(value) }
            } catch (e: Exception) {
                main.post { result.error("backup_folder", e.toString(), null) }
            }
        }
    }

    private fun pick(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("backup_folder", "A folder is already being picked", null)
            return
        }
        pendingPick = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
            .addFlags(PERMISSIONS or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        try {
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, PICK_REQUEST)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            result.error("backup_folder", e.toString(), null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_REQUEST) return false
        val result = pendingPick ?: return true
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return true
        }
        run(result) {
            resolver.takePersistableUriPermission(uri, PERMISSIONS)
            mapOf("uri" to uri.toString(), "name" to folderName(uri))
        }
        return true
    }

    private fun rootOf(tree: Uri): Uri =
        DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))

    private fun folderName(tree: Uri): String =
        resolver.query(rootOf(tree), arrayOf(Document.COLUMN_DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
            ?: throw IOException("The folder is not available")

    private fun list(tree: Uri): List<Map<String, String>> {
        val children =
            DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
        val columns = arrayOf(Document.COLUMN_DOCUMENT_ID, Document.COLUMN_DISPLAY_NAME, Document.COLUMN_MIME_TYPE)
        val cursor = resolver.query(children, columns, null, null, null)
            ?: throw IOException("The folder is not available")
        return cursor.use {
            buildList {
                while (it.moveToNext()) {
                    if (it.getString(2) == Document.MIME_TYPE_DIR) continue
                    add(mapOf("id" to it.getString(0), "name" to (it.getString(1) ?: "")))
                }
            }
        }
    }

    /** Copies [source] into a new document and returns its id; leaves nothing behind on failure. */
    private fun write(tree: Uri, source: File, name: String): String {
        val document = DocumentsContract.createDocument(resolver, rootOf(tree), "application/octet-stream", name)
            ?: throw IOException("The document could not be created")
        try {
            val output = resolver.openOutputStream(document, "w")
                ?: throw IOException("The document could not be opened")
            output.use { out -> source.inputStream().use { it.copyTo(out) } }
        } catch (e: Exception) {
            runCatching { DocumentsContract.deleteDocument(resolver, document) }
            throw e
        }
        return DocumentsContract.getDocumentId(document)
    }

    private fun read(document: Uri, target: File) {
        val input = resolver.openInputStream(document) ?: throw IOException("The document could not be opened")
        input.use { stream -> target.outputStream().use { stream.copyTo(it) } }
    }

    private companion object {
        const val PICK_REQUEST = 0x4241
        const val PERMISSIONS = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    }
}
