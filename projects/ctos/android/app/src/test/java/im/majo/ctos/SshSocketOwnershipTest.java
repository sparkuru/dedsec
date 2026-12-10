package im.majo.ctos;

import static org.junit.Assert.*;
import java.io.IOException;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.Test;

/** Descriptor handoff receipts: adopted native owner retry versus a consumed raw descriptor. */
public final class SshSocketOwnershipTest {
    private static final class NativeOwner implements AutoCloseable {
        final AtomicInteger closes = new AtomicInteger();
        final boolean failFirst;
        NativeOwner(boolean failFirst) { this.failFirst = failFirst; }
        @Override public void close() throws IOException {
            int attempt = closes.incrementAndGet();
            if (failFirst && attempt == 1) throw new IOException("Synthetic retryable native close failure");
        }
    }

    @Test public void adoptedNativeCloseFailureRetainsTheSameOwnerForRetry() throws Exception {
        NativeOwner owner = new NativeOwner(true);
        SshSocketOwnership ownership = new SshSocketOwnership(41, fd -> fail("raw close must not run"));
        ownership.prepareNativeOwner(owner);
        ownership.nativeAdopted();
        try { ownership.close(); fail("The first native close was expected to fail"); }
        catch (IOException expected) { }
        assertEquals(1, owner.closes.get());
        ownership.close();
        assertEquals(2, owner.closes.get());
        ownership.close();
        assertEquals(2, owner.closes.get());
    }

    @Test public void rawCloseFailureConsumesTheDescriptorAndIsNeverRetried() throws Exception {
        AtomicInteger closes = new AtomicInteger();
        SshSocketOwnership ownership = new SshSocketOwnership(42, fd -> {
            closes.incrementAndGet();
            throw new IOException("Synthetic consumed raw close failure");
        });
        try { ownership.close(); fail("The raw close was expected to fail"); }
        catch (IOException expected) { }
        ownership.close();
        ownership.close();
        assertEquals(1, closes.get());
    }

    @Test public void descriptorIsUnavailableAfterAdoptionOrClose() throws Exception {
        SshSocketOwnership adopted = new SshSocketOwnership(43, fd -> fail("raw close must not run"));
        adopted.prepareNativeOwner(new NativeOwner(false));
        adopted.nativeAdopted();
        try { adopted.descriptor(); fail("An adopted descriptor must not be read again"); }
        catch (IllegalStateException expected) { }
        adopted.close();
        try { adopted.descriptor(); fail("A closed descriptor must not be read again"); }
        catch (IllegalStateException expected) { }
        SshSocketOwnership raw = new SshSocketOwnership(44, fd -> { });
        raw.close();
        try { raw.descriptor(); fail("A closed raw descriptor must not be read again"); }
        catch (IllegalStateException expected) { }
    }

    @Test public void ownershipBelongsToItsCreatingThread() throws Exception {
        SshSocketOwnership ownership = new SshSocketOwnership(45, fd -> { });
        AtomicReference<Throwable> failure = new AtomicReference<>();
        Thread other = new Thread(() -> {
            try { ownership.close(); }
            catch (Throwable rejected) { failure.set(rejected); }
        }, "fixture-foreign-owner");
        other.start(); other.join(10_000);
        assertFalse(other.isAlive());
        assertTrue(failure.get() instanceof IllegalStateException);
        ownership.close();
    }
}
