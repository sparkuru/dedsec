package im.majo.ctos;

import static org.junit.Assert.*;

import java.io.File;
import java.io.FileOutputStream;
import org.junit.Rule;
import org.junit.Test;
import org.junit.rules.TemporaryFolder;

/** API 28/29 AtomicFile writes base directly; the previous generation is .bak. */
public final class VaultStoreGuardTest {
    @Rule public final TemporaryFolder directory = new TemporaryFolder();

    @Test public void guardReadsTheCommittedGenerationNeverThePendingWrite() throws Exception {
        File base = new File(directory.getRoot(), "app-secrets.bin");
        File backup = new File(base.getPath() + ".bak");
        File pending = new File(base.getPath() + ".new");
        assertNull("No previous generation exists", VaultStore.readableGuardFile(base));

        write(base, 1);
        assertEquals(base, VaultStore.readableGuardFile(base));

        // API 30+: the pending write is .new and base remains the committed generation.
        write(pending, 2);
        assertEquals("The guard must ignore the pending .new", base, VaultStore.readableGuardFile(base));
        assertTrue(pending.delete());

        // API 28/29: startWrite() moves base to .bak and writes the new data into base.
        assertTrue(base.renameTo(backup));
        write(base, 3);
        assertEquals("The guard must read the committed .bak, not the in-progress base",
                backup, VaultStore.readableGuardFile(base));

        // A crashed legacy write can leave both; .bak is still the committed generation.
        assertEquals(backup, VaultStore.readableGuardFile(base));

        // Post-finishWrite on API 28/29: base is committed and .bak is deleted.
        assertTrue(backup.delete());
        assertEquals(base, VaultStore.readableGuardFile(base));
    }

    private static void write(File file, int value) throws Exception {
        try (FileOutputStream out = new FileOutputStream(file)) { out.write(value); }
    }
}
