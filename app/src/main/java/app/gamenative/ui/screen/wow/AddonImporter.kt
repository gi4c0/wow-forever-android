package app.gamenative.ui.screen.wow

import android.content.res.AssetManager
import java.io.File
import java.io.IOException
import java.util.zip.ZipFile

/**
 * Installs add-ons from a downloaded .zip into the game's Interface/AddOns folder, so players don't need a PC to add
 * them. There's no catalog or update checking; players download add-ons themselves.
 */
internal object AddonImporter {
    /** App assets folder holding add-ons that ship with the app, one folder per add-on. */
    const val BUNDLED_DIR = "addons"

    // Flavor suffixes on .toc names, e.g. "Details_Mainline.toc" belongs to the "Details" folder.
    private val FLAVOR_SUFFIX = Regex("[_-](Mainline|Classic|Vanilla|TBC|BCC|Wrath|WOTLKC|Cata|Mists|Standard)$", RegexOption.IGNORE_CASE)

    /**
     * Extracts every add-on in [zip] into [addonsDir], replacing an existing copy of each, and returns their folder
     * names. An add-on is the shallowest folder holding a .toc file; .toc files deeper inside it (bundled libraries)
     * stay part of it. Zips that wrap the add-on in an extra folder, like GitHub downloads, or have its .toc at the
     * root, are installed under the name of the .toc.
     */
    fun install(zip: File, addonsDir: File): List<String> = ZipFile(zip).use { archive ->
        // Zips made on a Mac also carry "__MACOSX/" folders of "._" metadata files.
        val files = archive.entries().toList().filterNot {
            it.isDirectory || it.name.startsWith("__MACOSX/") || it.name.substringAfterLast('/').startsWith("._")
        }
        val tocs = files.map { it.name }.filter { it.endsWith(".toc", ignoreCase = true) }
        val dirs = tocs.map { it.substringBeforeLast('/', "") }.toSet()
        fun isInside(dir: String, parent: String) = dir != parent && (parent.isEmpty() || dir.startsWith("$parent/"))
        val roots = tocs.associate { toc -> toc.substringBeforeLast('/', "") to addonName(toc) }
            .filterKeys { dir -> dirs.none { isInside(dir, it) } }
        if (roots.isEmpty()) throw IOException("No add-ons found in this file. Add-ons have a .toc file inside.")

        addonsDir.mkdirs()
        val base = addonsDir.canonicalFile
        roots.forEach { (dir, name) ->
            val target = File(base, name).canonicalFile
            if (target.parentFile != base) throw IOException("Invalid add-on name: $name")
            target.deleteRecursively()
            val prefix = if (dir.isEmpty()) "" else "$dir/"
            files.filter { it.name.startsWith(prefix) }.forEach { entry ->
                val dest = File(target, entry.name.removePrefix(prefix)).canonicalFile
                // Rejects entries like "../../x" that would write outside the add-on folder.
                if (!dest.path.startsWith(target.path + File.separator)) throw IOException("Invalid path in zip: ${entry.name}")
                dest.parentFile?.mkdirs()
                archive.getInputStream(entry).use { input -> dest.outputStream().use { input.copyTo(it) } }
            }
        }
        roots.values.sorted()
    }

    /**
     * Installs the add-ons bundled in the app's [BUNDLED_DIR] assets into [addonsDir]. A bundled add-on is copied
     * only when it's missing or its .toc "## Version:" differs from the installed copy's, so edits players make to
     * the installed files stay until an app update ships a new version, which then replaces the whole folder.
     * Bump the add-on's .toc version with every change meant to reach players. Saved settings live in WTF/, not in
     * the add-on folder, so they survive a replacement. Players who don't want one can disable it in the in-game
     * AddOns list.
     */
    fun installBundled(assets: AssetManager, addonsDir: File) {
        assets.list(BUNDLED_DIR).orEmpty().forEach { name ->
            val toc = "$name.toc"
            val bundled = assets.open("$BUNDLED_DIR/$name/$toc").use { tocVersion(it.reader().readText()) }
            val target = File(addonsDir, name)
            val installedToc = File(target, toc)
            if (installedToc.exists() && tocVersion(installedToc.readText()) == bundled) return@forEach
            target.deleteRecursively()
            copyAssets(assets, "$BUNDLED_DIR/$name", target)
        }
    }

    private fun tocVersion(toc: String): String? =
        toc.lineSequence().firstOrNull { it.startsWith("## Version:") }?.substringAfter(':')?.trim()

    // AssetManager.list returns no children for a file, so a path without children is copied as a file.
    private fun copyAssets(assets: AssetManager, path: String, dest: File) {
        val children = assets.list(path).orEmpty()
        if (children.isEmpty()) {
            dest.parentFile?.mkdirs()
            assets.open(path).use { input -> dest.outputStream().use { input.copyTo(it) } }
        } else {
            children.forEach { copyAssets(assets, "$path/$it", File(dest, it)) }
        }
    }

    // WoW only loads an add-on whose folder matches its .toc, so a folder that matches is kept as is.
    private fun addonName(toc: String): String {
        val tocName = toc.substringAfterLast('/').substringBeforeLast('.')
        val folder = toc.substringBeforeLast('/', "").substringAfterLast('/')
        return if (folder.isNotEmpty() && tocName.startsWith(folder, ignoreCase = true)) folder else tocName.replace(FLAVOR_SUFFIX, "")
    }
}
