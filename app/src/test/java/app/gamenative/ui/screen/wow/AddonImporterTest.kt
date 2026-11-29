package app.gamenative.ui.screen.wow

import android.content.res.AssetManager
import io.mockk.every
import io.mockk.mockk
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.io.IOException
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

class AddonImporterTest {
    @get:Rule
    val tempFolder = TemporaryFolder()

    private val addonsDir by lazy { File(tempFolder.root, "AddOns") }

    private fun zip(vararg entries: String): File {
        val file = tempFolder.newFile("addon${System.nanoTime()}.zip")
        ZipOutputStream(file.outputStream()).use { out ->
            entries.forEach { name ->
                out.putNextEntry(ZipEntry(name))
                out.write(name.toByteArray())
                out.closeEntry()
            }
        }
        return file
    }

    @Test
    fun install_extractsEachTopLevelAddonWithItsBundledLibraries() {
        val installed = AddonImporter.install(
            zip(
                "DBM-Core/DBM-Core.toc",
                "DBM-Core/Libs/LibStub/LibStub.toc",
                "DBM-Core/Libs/LibStub/LibStub.lua",
                "DBM-StatusBarTimers/DBM-StatusBarTimers.toc",
            ),
            addonsDir,
        )

        assertEquals(listOf("DBM-Core", "DBM-StatusBarTimers"), installed)
        assertTrue(File(addonsDir, "DBM-Core/Libs/LibStub/LibStub.lua").isFile)
        assertFalse(File(addonsDir, "LibStub").exists())
    }

    @Test
    fun install_namesAWrappedAddonAfterItsToc() {
        val installed = AddonImporter.install(zip("MyAddon-main/MyAddon_Mainline.toc", "MyAddon-main/core.lua"), addonsDir)

        assertEquals(listOf("MyAddon"), installed)
        assertTrue(File(addonsDir, "MyAddon/core.lua").isFile)
    }

    @Test
    fun install_handlesATocAtTheRootAndIgnoresMacMetadata() {
        val installed = AddonImporter.install(
            zip("Bagnon.toc", "main.lua", "libs/AceAddon/AceAddon.toc", "__MACOSX/._Bagnon.toc", "._main.lua"),
            addonsDir,
        )

        assertEquals(listOf("Bagnon"), installed)
        assertTrue(File(addonsDir, "Bagnon/libs/AceAddon/AceAddon.toc").isFile)
        assertFalse(File(addonsDir, "Bagnon/._main.lua").exists())
    }

    @Test
    fun install_replacesAnOlderCopy() {
        File(addonsDir, "Details/old.lua").apply { parentFile?.mkdirs(); writeText("old") }

        AddonImporter.install(zip("Details/Details.toc", "Details/new.lua"), addonsDir)

        assertFalse(File(addonsDir, "Details/old.lua").exists())
        assertTrue(File(addonsDir, "Details/new.lua").isFile)
    }

    @Test
    fun install_rejectsZipsWithoutAddonsOrWithEscapingPaths() {
        assertThrows(IOException::class.java) { AddonImporter.install(zip("readme.txt"), addonsDir) }
        assertThrows(IOException::class.java) { AddonImporter.install(zip("Evil/Evil.toc", "Evil/../../escaped.lua"), addonsDir) }
        assertFalse(File(tempFolder.root, "escaped.lua").exists())
    }

    private fun bundledAssets(version: String): AssetManager {
        val files = mapOf(
            "addons/Fingers/Fingers.toc" to "## Title: Fingers\n## Version: $version\n",
            "addons/Fingers/Libs/Lib.lua" to "lib $version",
        )
        val dirs = mapOf(
            "addons" to arrayOf("Fingers"),
            "addons/Fingers" to arrayOf("Fingers.toc", "Libs"),
            "addons/Fingers/Libs" to arrayOf("Lib.lua"),
        )
        val assets = mockk<AssetManager>()
        every { assets.list(any()) } answers { dirs[firstArg()] ?: emptyArray() }
        every { assets.open(any()) } answers { files.getValue(firstArg()).byteInputStream() }
        return assets
    }

    @Test
    fun installBundled_installsMissingAddon() {
        AddonImporter.installBundled(bundledAssets("1.0"), addonsDir)

        assertTrue(File(addonsDir, "Fingers/Fingers.toc").readText().contains("## Version: 1.0"))
        assertEquals("lib 1.0", File(addonsDir, "Fingers/Libs/Lib.lua").readText())
    }

    @Test
    fun installBundled_keepsPlayerEditsWhileVersionIsUnchanged() {
        AddonImporter.installBundled(bundledAssets("1.0"), addonsDir)
        File(addonsDir, "Fingers/Libs/Lib.lua").writeText("edited")
        File(addonsDir, "Fingers/Extra.lua").writeText("added")

        AddonImporter.installBundled(bundledAssets("1.0"), addonsDir)

        assertEquals("edited", File(addonsDir, "Fingers/Libs/Lib.lua").readText())
        assertTrue(File(addonsDir, "Fingers/Extra.lua").exists())
    }

    @Test
    fun installBundled_replacesFolderWhenBundledVersionChanges() {
        AddonImporter.installBundled(bundledAssets("1.0"), addonsDir)
        File(addonsDir, "Fingers/Extra.lua").writeText("added")

        AddonImporter.installBundled(bundledAssets("1.1"), addonsDir)

        assertEquals("lib 1.1", File(addonsDir, "Fingers/Libs/Lib.lua").readText())
        assertFalse(File(addonsDir, "Fingers/Extra.lua").exists())
    }
}
