package com.stoppdoom.stoppdoom.sound

import android.content.Context
import android.media.MediaCodecList
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import com.stoppdoom.stoppdoom.data.SoundAsset
import java.io.File
import java.io.InputStream
import java.util.UUID

internal class SoundImportException(message: String) : Exception(message)

internal class SoundFiles(private val context: Context) {
    private val directory get() = File(context.filesDir, "doom-sounds")

    fun localFile(asset: SoundAsset): File {
        require(asset.source == "private" && asset.resource == asset.id && UUID.fromString(asset.id).toString() == asset.id)
        return File(directory, asset.id)
    }

    fun import(uri: Uri): SoundAsset {
        require(uri.scheme == "content")
        val resolver = context.contentResolver
        val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }?.substringBeforeLast('.')?.filterNot { it.isISOControl() || it in '\u202a'..'\u202e' || it in '\u2066'..'\u2069' }
            ?.trim()?.take(60)?.ifBlank { null } ?: "Imported sound"
        return checkNotNull(resolver.openInputStream(uri)).use { store(it, name) }
    }

    fun store(input: InputStream, name: String): SoundAsset {
        val id = UUID.randomUUID().toString()
        check(directory.isDirectory || directory.mkdirs())
        val file = File(directory, id)
        try {
            file.outputStream().use { output ->
                val buffer = ByteArray(16_384)
                var total = 0
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    total += read
                    if (total > MAX_FILE_BYTES) {
                        throw SoundImportException("Audio files must be 32 MB or smaller.")
                    }
                    output.write(buffer, 0, read)
                }
            }
            val extractor = MediaExtractor()
            val audioFormat = try {
                extractor.setDataSource(file.path)
                (0 until extractor.trackCount)
                    .map(extractor::getTrackFormat)
                    .firstOrNull { it.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") == true }
            } finally {
                extractor.release()
            } ?: throw SoundImportException("Unsupported audio format. Choose a playable audio file.")
            if (MediaCodecList(MediaCodecList.REGULAR_CODECS)
                    .findDecoderForFormat(audioFormat) == null) {
                throw SoundImportException("This audio format is not supported by this device.")
            }
            val metadata = MediaMetadataRetriever()
            val duration = try {
                metadata.setDataSource(file.path)
                if (metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_AUDIO) != "yes" ||
                    metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_HAS_VIDEO) == "yes") {
                    throw SoundImportException("Unsupported file. Choose an audio-only file.")
                }
                metadata.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
            } finally {
                metadata.release()
            }
            if (duration == null || duration < 100) {
                throw SoundImportException("Unsupported or unreadable audio format.")
            }
            if (duration > MAX_DURATION_MS) {
                throw SoundImportException("Audio clips must be 30 seconds or shorter.")
            }
            return SoundAsset(id, name, "private", id, duration)
        } catch (failure: Exception) {
            file.delete()
            throw failure
        }
    }

    private companion object {
        const val MAX_DURATION_MS = 30_000L
        const val MAX_FILE_BYTES = 32 * 1024 * 1024
    }
}
