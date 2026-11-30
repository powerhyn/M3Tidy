package dev.meroomong.bulletjournal.data

import com.dropbox.core.v2.DbxClientV2
import com.dropbox.core.v2.files.DownloadErrorException
import com.dropbox.core.v2.files.FileMetadata
import com.dropbox.core.v2.files.ListFolderErrorException
import com.dropbox.core.v2.files.UploadErrorException
import com.dropbox.core.v2.files.WriteMode
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream

/**
 * Dropbox의 할 일 폴더 하나(`/할일`)만 다룬다.
 * 앱은 "App folder" 권한이라 `Apps/M3BulletJournal/` 밖은 볼 수 없다.
 */
class DropboxStore(private val client: DbxClientV2, private val root: String = "/할일") {
    /** 내가 본 버전과 원격 버전이 다르다(그 사이 맥이 바꿈). */
    class Conflict : Exception()

    data class Remote(val text: String, val rev: String)

    private fun path(name: String): String {
        require(!name.contains("/") && name != "." && name != "..") { "폴더 밖 경로" }
        return "$root/$name"
    }

    /** 폴더 맨 위의 파일 이름들. 폴더가 아직 없으면 빈 목록. */
    fun listNames(): List<String> {
        val names = mutableListOf<String>()
        try {
            var result = client.files().listFolder(root)
            while (true) {
                result.entries.filterIsInstance<FileMetadata>().forEach { names += it.name }
                if (!result.hasMore) break
                result = client.files().listFolderContinue(result.cursor)
            }
        } catch (e: ListFolderErrorException) {
            if (e.errorValue.isPath && e.errorValue.pathValue.isNotFound) return emptyList()
            throw e
        }
        return names
    }

    /** 없으면 null. */
    fun download(name: String): Remote? = try {
        val out = ByteArrayOutputStream()
        val meta = client.files().download(path(name)).download(out)
        Remote(out.toString(Charsets.UTF_8.name()), meta.rev)
    } catch (e: DownloadErrorException) {
        if (e.errorValue.isPath && e.errorValue.pathValue.isNotFound) null else throw e
    }

    /** `rev`가 null이면 새 파일로, 있으면 그 버전일 때만 덮어쓴다. 새 rev를 돌려준다. */
    fun upload(name: String, text: String, rev: String?): String = try {
        client.files().uploadBuilder(path(name))
            .withMode(if (rev == null) WriteMode.ADD else WriteMode.update(rev))
            .withStrictConflict(true)
            .withMute(true)
            .uploadAndFinish(ByteArrayInputStream(text.toByteArray(Charsets.UTF_8)))
            .rev
    } catch (e: UploadErrorException) {
        if (e.errorValue.isPath && e.errorValue.pathValue.reason.isConflict) throw Conflict()
        throw e
    }
}
