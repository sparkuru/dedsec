package im.majo.ctos;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertTrue;
import static org.junit.Assert.fail;

import java.io.ByteArrayOutputStream;
import java.io.DataOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import org.junit.Test;

/** Wire/registry contract tests; no executable, shell, secret, or endpoint is used. */
public final class SshNativeRoleBootstrapTest {
    private static final class Clock implements SshRoleContext.Clock {
        long now = 1_000;
        @Override public long now() { return now; }
    }

    private static final class View implements SshRoleContext.PublicView {
        boolean active = true;
        @Override public boolean active() { return active; }
    }

    @Test public void systemIdentityWireRequiresTwoBoundedStrictUtf8Fields() throws Exception {
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream output = new DataOutputStream(bytes);
        for (String value : new String[] {"用户", "android-host"}) {
            byte[] text = value.getBytes(StandardCharsets.UTF_8);
            output.writeShort(text.length);
            output.write(text);
        }
        byte[] valid = bytes.toByteArray();
        assertArrayEquals(new String[] {"用户", "android-host"},
                SshNativeRoleBootstrap.decodeSystemIdentity(valid));
        for (byte[] invalid : new byte[][] {null, new byte[0],
                new byte[] {0, 1, (byte) 0xff, 0, 1, 'x'},
                new byte[] {0, 1, 0, 0, 1, 'x'},
                new byte[] {0, 0, 0, 1, 'x'},
                Arrays.copyOf(valid, valid.length - 1), Arrays.copyOf(valid, valid.length + 1)}) {
            try { SshNativeRoleBootstrap.decodeSystemIdentity(invalid); fail("invalid OS identity"); }
            catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
        }
    }

    @Test public void decodesAndIssuesOnlyWithExplicitNativeOwnership() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(7, 42, 1001, 1, 3, 22, 30_000,
                "connection_7", "target:user@example.invalid:22", "example.invalid", "view_7",
                4, 5);
        SshNativeRoleBootstrap.Decoded decoded = SshNativeRoleBootstrap.decode(wire, clock);
        assertEquals(7, decoded.token);
        assertEquals(42, decoded.ownerUid);
        assertEquals(1001, decoded.bootstrap.ownerPid);
        assertEquals(3, decoded.bootstrap.hop);
        assertEquals("connection_7", decoded.bootstrap.connectionId);
        assertEquals(SshRoleContext.Program.CLIENT, decoded.bootstrap.program);

        SshRoleRegistry registry = new SshRoleRegistry(clock);
        SshNativeRoleBootstrap.Issued issued = SshNativeRoleBootstrap.issue(wire, registry,
                new View(), clock, record -> record.token == 7 && record.ownerUid == 42
                        && record.bootstrap.ownerPid == 1001
                        && record.bootstrap.hop == 3
                        && record.bootstrap.connectionId.equals("connection_7")
                        && record.bootstrap.targetIdentity.equals("target:user@example.invalid:22")
                        && record.bootstrap.host.equals("example.invalid")
                        && record.bootstrap.port == 22
                        && record.bootstrap.publicViewId.equals("view_7")
                        && assertBytes(record.bootstrap.roleNonce, 4)
                        && assertBytes(record.bootstrap.connectionBinding, 5));
        try {
            assertEquals(7, issued.token);
            assertEquals(42, issued.ownerUid);
            assertNotNull(issued.role);
            assertEquals("view_7", issued.role.publicViewId);
            assertTrue(issued.role.active());
        } finally {
            registry.release(issued.role);
        }
    }

    @Test public void decodedRetainsAnImmutableCanonicalWireCopy() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(14, 42, 1001, 1, 0, 22, 30_000,
                "connection_14", "target:user@example.invalid:22", "example.invalid", "view_14",
                8, 9);
        byte[] expected = wire.clone();
        SshNativeRoleBootstrap.Decoded decoded = SshNativeRoleBootstrap.decode(wire, clock);

        wire[0] = 0;
        assertArrayEquals(expected, decoded.canonicalWire());
        byte[] returned = decoded.canonicalWire();
        returned[0] = 0;
        assertArrayEquals(expected, decoded.canonicalWire());
    }

    @Test public void productionOwnershipFactoryIsExplicitAndDoesNotLoadNativeForHostTests() {
        assertNotNull(SshNativeRoleBootstrap.productionOwnership());
        assertNotNull(SshNativeRoleBootstrap.productionRelease());
    }

    @Test public void unissuedOwnerSurvivesIssueFailureAndRetriesNativeCleanup() throws Exception {
        for (int mode = 0; mode < 3; mode++) {
            Clock clock = new Clock();
            View view = new View();
            byte[] wire = record(25, 42, 1001, 1, 0, 22, 30_000,
                    "connection_25", "target:user@example.invalid:22", "example.invalid", "view_25",
                    4, 5);
            byte[] nativeWire = wire.clone();
            SshRoleRegistry registry = new SshRoleRegistry(clock);
            boolean[] failRelease = {true};
            int[] releases = {0};
            final boolean owned = mode != 2;
            SshRoleContext.Bootstrap bootstrap = SshNativeRoleBootstrap.decode(wire, clock).bootstrap;
            SshNativeRoleBootstrap.Unissued pending = SshNativeRoleBootstrap.prepare(
                    bootstrap, request -> nativeWire, decoded -> owned, (token, uid) -> {
                        assertEquals(25, token);
                        assertEquals(42, uid);
                        releases[0]++;
                        if (failRelease[0]) throw new IOException("unconfirmed native close");
                    });
            try {
                pending.open();
                if (mode == 0) clock.now = bootstrap.deadline;
                if (mode == 1) view.active = false;
                try { pending.issue(registry, view, clock); fail("issue must reject stale ownership: " + mode); }
                catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
                assertEquals(0, registry.size());
                try { pending.closeUnissued(); fail("cleanup failure must remain visible"); }
                catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
                assertArrayEquals(wire, nativeWire);
                failRelease[0] = false;
                pending.closeUnissued();
                pending.closeUnissued();
                assertEquals(2, releases[0]);
                assertArrayEquals(new byte[nativeWire.length], nativeWire);
            } finally { registry.close(); }
        }
    }

    @Test public void unissuedCleanupCannotCloseTransferredRoleOrRunOnForeignThread() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(26, 42, 1001, 1, 0, 22, 30_000,
                "connection_26", "target:user@example.invalid:22", "example.invalid", "view_26", 4, 5);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        int[] releases = {0};
        SshNativeRoleBootstrap.Unissued pending = SshNativeRoleBootstrap.prepare(
                SshNativeRoleBootstrap.decode(wire, clock).bootstrap, bootstrap -> wire.clone(),
                decoded -> true, (token, uid) -> releases[0]++);
        pending.open();
        java.util.concurrent.atomic.AtomicReference<Throwable> observed =
                new java.util.concurrent.atomic.AtomicReference<>();
        Thread foreign = new Thread(() -> {
            try { pending.closeUnissued(); }
            catch (Throwable failure) { observed.set(failure); }
        });
        foreign.start(); foreign.join();
        assertTrue(observed.get() instanceof VaultException);
        assertEquals(0, releases[0]);
        SshNativeRoleBootstrap.Issued issued = pending.issue(registry, new View(), clock);
        try {
            try { pending.closeUnissued(); fail("issued role belongs to its new owner"); }
            catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
            assertEquals(0, releases[0]);
            assertTrue(issued.role.active());
        } finally {
            SshNativeRoleBootstrap.release(issued, registry, (token, uid) -> releases[0]++);
            registry.close();
        }
        assertEquals(1, releases[0]);
    }

    @Test public void failedNativeOpenHasNoUnissuedRoleToRelease() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(27, 42, 1001, 1, 0, 22, 30_000,
                "connection_27", "target:user@example.invalid:22", "example.invalid", "view_27", 4, 5);
        int[] releases = {0};
        SshNativeRoleBootstrap.Unissued pending = SshNativeRoleBootstrap.prepare(
                SshNativeRoleBootstrap.decode(wire, clock).bootstrap,
                bootstrap -> { throw new IOException("native open failed"); }, decoded -> true,
                (token, uid) -> releases[0]++);
        try { pending.open(); fail("open failure must be visible"); }
        catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
        pending.closeUnissued();
        pending.closeUnissued();
        assertEquals(0, releases[0]);
    }

    @Test public void successfulReleaseClosesNativeBeforeJavaRole() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(15, 42, 1001, 1, 0, 22, 30_000,
                "connection_15", "target:user@example.invalid:22", "example.invalid", "view_15",
                4, 5);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        SshNativeRoleBootstrap.Issued issued = SshNativeRoleBootstrap.issue(wire, registry,
                new View(), clock, record -> true);
        try {
            final boolean[] called = {false};
            SshNativeRoleBootstrap.release(issued, registry, (token, ownerUid) -> {
                assertEquals(15, token);
                assertEquals(42, ownerUid);
                assertEquals(1, registry.size());
                assertTrue(issued.role.active());
                called[0] = true;
            });
            assertTrue(called[0]);
            assertEquals(0, registry.size());
            assertFalse(issued.role.active());
        } finally {
            registry.close();
        }
    }

    @Test public void failedNativeReleaseKeepsJavaRoleAndCanBeRetried() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(16, 42, 1001, 1, 0, 22, 30_000,
                "connection_16", "target:user@example.invalid:22", "example.invalid", "view_16",
                4, 5);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        SshNativeRoleBootstrap.Issued issued = SshNativeRoleBootstrap.issue(wire, registry,
                new View(), clock, record -> true);
        try {
            try {
                SshNativeRoleBootstrap.release(issued, registry, (token, ownerUid) -> {
                    assertEquals(16, token);
                    assertEquals(42, ownerUid);
                    throw new IOException("native close failed");
                });
                fail("native cleanup failure must be visible");
            } catch (VaultException failure) {
                assertEquals("SSH_ROLE_REQUIRED", failure.code);
            }
            assertEquals(1, registry.size());
            assertTrue(issued.role.active());

            SshNativeRoleBootstrap.release(issued, registry, (token, ownerUid) -> {
                assertEquals(16, token);
                assertEquals(42, ownerUid);
            });
            assertEquals(0, registry.size());
            assertFalse(issued.role.active());
        } finally {
            registry.close();
        }
    }

    @Test public void linkageFailureAlsoLeavesJavaRoleRegistered() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(17, 42, 1001, 1, 0, 22, 30_000,
                "connection_17", "target:user@example.invalid:22", "example.invalid", "view_17",
                4, 5);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        SshNativeRoleBootstrap.Issued issued = SshNativeRoleBootstrap.issue(wire, registry,
                new View(), clock, record -> true);
        try {
            try {
                SshNativeRoleBootstrap.release(issued, registry, (token, ownerUid) -> {
                    throw new UnsatisfiedLinkError("fixture does not load JNI");
                });
                fail("linkage failure must be visible");
            } catch (VaultException failure) {
                assertEquals("SSH_ROLE_REQUIRED", failure.code);
            }
            assertEquals(1, registry.size());
            assertTrue(issued.role.active());
        } finally {
            registry.close();
        }
    }

    @Test public void mismatchedReleaseInputCannotTouchNativeOrJavaRole() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(18, 42, 1001, 1, 0, 22, 30_000,
                "connection_18", "target:user@example.invalid:22", "example.invalid", "view_18",
                4, 5);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        SshRoleRegistry otherRegistry = new SshRoleRegistry(clock);
        SshNativeRoleBootstrap.Issued issued = SshNativeRoleBootstrap.issue(wire, registry,
                new View(), clock, record -> true);
        try {
            try {
                SshNativeRoleBootstrap.release(issued, otherRegistry, (token, ownerUid) ->
                        fail("a mismatched registry must not invoke native cleanup"));
                fail("mismatched registry must be rejected");
            } catch (VaultException failure) {
                assertEquals("SSH_ROLE_REQUIRED", failure.code);
            }
            assertEquals(1, registry.size());
            assertTrue(issued.role.active());

            try {
                SshNativeRoleBootstrap.release(null, registry, (token, ownerUid) ->
                        fail("malformed lifecycle input must not invoke native cleanup"));
                fail("null issued record must be rejected");
            } catch (VaultException failure) {
                assertEquals("SSH_ROLE_REQUIRED", failure.code);
            }
            assertEquals(1, registry.size());
            assertTrue(issued.role.active());

            try {
                SshNativeRoleBootstrap.release(issued, registry, (token, ownerUid) ->
                        { throw new IllegalStateException("native callback failed"); });
                fail("unexpected native callback failure must be visible");
            } catch (VaultException failure) {
                assertEquals("SSH_ROLE_REQUIRED", failure.code);
            }
            assertEquals(1, registry.size());
            assertTrue(issued.role.active());
        } finally {
            otherRegistry.close();
            registry.close();
        }
    }

    @Test public void roleCleanupFailureKeepsRegistryOwnershipAndSkipsNativeReleaseOnRetry() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(19, 42, 1001, 1, 0, 22, 30_000,
                "connection_19", "target:user@example.invalid:22", "example.invalid", "view_19",
                4, 5);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        SshNativeRoleBootstrap.Issued issued = SshNativeRoleBootstrap.issue(wire, registry,
                new View(), clock, record -> true);
        java.lang.reflect.Field failed = SshRoleContext.class.getDeclaredField("cleanupFailed");
        failed.setAccessible(true);
        java.lang.reflect.Field failure = SshRoleContext.class.getDeclaredField("cleanupFailure");
        failure.setAccessible(true);
        failed.setBoolean(issued.role, true);
        failure.set(issued.role, new IllegalStateException("fixture role cleanup is unconfirmed"));
        try {
            try { registry.release(issued.role); fail("unconfirmed role cleanup must be visible"); }
            catch (IllegalStateException expected) { assertTrue(expected.getMessage().contains("unconfirmed")); }
            assertEquals(1, registry.size());
            try { registry.close(); fail("registry close must retain the unconfirmed role"); }
            catch (IllegalStateException expected) { assertTrue(expected.getMessage().contains("unconfirmed")); }
            assertEquals(1, registry.size());

            java.lang.reflect.Field nativeReleased =
                    SshNativeRoleBootstrap.Issued.class.getDeclaredField("nativeReleased");
            nativeReleased.setAccessible(true);
            nativeReleased.setBoolean(issued, true);
            failed.setBoolean(issued.role, false);
            failure.set(issued.role, null);
            int[] nativeCalls = {0};
            SshNativeRoleBootstrap.release(issued, registry, (token, ownerUid) -> nativeCalls[0]++);
            assertEquals("confirmed native release must not be repeated", 0, nativeCalls[0]);
            assertEquals(0, registry.size());
            assertFalse(issued.role.active());
        } finally {
            registry.close();
        }
    }

    @Test public void openRejectsInvalidBootstrapBeforeNativeBoundary() throws Exception {
        SshRoleContext.Bootstrap invalid = new SshRoleContext.Bootstrap(
                SshRoleContext.Program.CLIENT, 1001, 0, "connection_15",
                "target:user@example.invalid:22", "example.invalid", 22, "view_15",
                new byte[0], new byte[32], 30_000);
        try {
            SshNativeRoleBootstrap.open(invalid);
            fail("invalid bootstrap must not reach native open");
        } catch (VaultException failure) {
            assertEquals("SSH_ROLE_REQUIRED", failure.code);
        }
    }

    @Test public void refusesRoleIssueWhenNativeTokenOrUidIsNotOwned() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(13, 42, 1001, 1, 0, 22, 30_000,
                "connection_13", "target:user@example.invalid:22", "example.invalid", "view_13",
                6, 7);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        try {
            SshNativeRoleBootstrap.issue(wire, registry, new View(), clock, record -> false);
            fail("unowned native token must not issue a Java role");
        } catch (VaultException failure) {
            assertEquals("SSH_ROLE_REQUIRED", failure.code);
        }
        assertEquals(0, registry.size());

        try {
            SshNativeRoleBootstrap.issue(wire, registry, new View(), clock,
                    record -> record.token == 13 && record.ownerUid == 41);
            fail("a mismatched native UID must not issue a Java role");
        } catch (VaultException failure) {
            assertEquals("SSH_ROLE_REQUIRED", failure.code);
        }
        assertEquals(0, registry.size());

        try {
            SshNativeRoleBootstrap.issue(wire, registry, new View(), clock,
                    record -> record.token == 13 && record.ownerUid == 42
                            && record.bootstrap.connectionId.equals("different_connection"));
            fail("a mismatched native connection binding must not issue a Java role");
        } catch (VaultException failure) {
            assertEquals("SSH_ROLE_REQUIRED", failure.code);
        }
        assertEquals(0, registry.size());
    }

    @Test public void rejectsMalformedOrExpiredRecordsBeforeRoleIssue() throws Exception {
        Clock clock = new Clock();
        byte[] valid = record(8, 42, 1001, 2, 0, 22, 30_000,
                "connection_8", "target:user@example.invalid:22", "example.invalid", "view_8",
                4, 5);
        byte[] badMagic = valid.clone();
        badMagic[0] = 0;
        rejects(badMagic, clock);
        rejects(Arrays.copyOf(valid, valid.length - 1), clock);
        byte[] trailing = Arrays.copyOf(valid, valid.length + 1);
        rejects(trailing, clock);
        byte[] shell = record(9, 42, 1001, 1, 0, 22, 30_000,
                "connection;9", "target:user@example.invalid:22", "example.invalid", "view_9",
                4, 5);
        rejects(shell, clock);
        byte[] expired = record(10, 42, 1001, 1, 0, 22, 1,
                "connection_10", "target:user@example.invalid:22", "example.invalid", "view_10",
                4, 5);
        clock.now = 2_000;
        rejects(expired, clock);
    }

    @Test public void rejectsZeroBindingAndUnexpectedWireVersion() throws Exception {
        Clock clock = new Clock();
        byte[] zero = record(11, 42, 1001, 1, 0, 22, 30_000,
                "connection_11", "target:user@example.invalid:22", "example.invalid", "view_11",
                0, 5);
        rejects(zero, clock);
        byte[] version = record(12, 42, 1001, 1, 0, 22, 30_000,
                "connection_12", "target:user@example.invalid:22", "example.invalid", "view_12",
                4, 5);
        version[4] = 2;
        rejects(version, clock);
    }

    @Test public void chainedRecordsKeepPerHopTargetsAndExactChainIdentity() throws Exception {
        Clock clock = new Clock();
        byte[] jump = chainedRecord(41, 42, 1001, 2, 0, 2222, "target:jump-account",
                "target:final-connection", 7, 8);
        byte[] target = chainedRecord(42, 42, 1001, 1, 1, 2223, "target:target-account",
                "target:final-connection", 9, 8);
        SshNativeRoleBootstrap.Decoded jumpDecoded = SshNativeRoleBootstrap.decode(jump, clock);
        SshNativeRoleBootstrap.Decoded targetDecoded = SshNativeRoleBootstrap.decode(target, clock);
        assertEquals(SshRoleContext.IDENTITY_V2, jumpDecoded.bootstrap.identityVersion);
        assertEquals("target:jump-account", jumpDecoded.bootstrap.targetIdentity);
        assertEquals("target:target-account", targetDecoded.bootstrap.targetIdentity);
        assertEquals("target:final-connection", jumpDecoded.bootstrap.chainIdentity);
        assertEquals(jumpDecoded.bootstrap.chainIdentity, targetDecoded.bootstrap.chainIdentity);

        SshRoleRegistry registry = new SshRoleRegistry(clock);
        View view = new View();
        try {
            SshNativeRoleBootstrap.Issued first = SshNativeRoleBootstrap.issue(jump, registry,
                    view, clock, decoded -> Arrays.equals(jump, decoded.canonicalWire()));
            SshNativeRoleBootstrap.Issued second = SshNativeRoleBootstrap.issue(target, registry,
                    view, clock, decoded -> Arrays.equals(target, decoded.canonicalWire()));
            assertEquals(SshRoleContext.IDENTITY_V2, first.role.identityVersion);
            assertEquals("target:jump-account", first.role.targetIdentity);
            assertEquals("target:target-account", second.role.targetIdentity);
            assertEquals(first.role.chainIdentity, second.role.chainIdentity);
            assertFalse(first.role.binding().equals(second.role.binding()));
        } finally { registry.close(); }

        byte[] forged = jump.clone();
        forged[forged.length - 1] ^= 1;
        SshRoleRegistry other = new SshRoleRegistry(clock);
        try {
            try {
                SshNativeRoleBootstrap.issue(forged, other, view, clock,
                        decoded -> Arrays.equals(jump, decoded.canonicalWire()));
                fail("modified chain identity must not pass the exact ownership proof");
            } catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
            assertEquals(0, other.size());
        } finally { other.close(); }
    }

    @Test public void chainedRecordsRejectMissingInvalidAndTrailingIdentity() throws Exception {
        Clock clock = new Clock();
        byte[] valid = chainedRecord(43, 42, 1001, 2, 0, 2222, "target:jump-account",
                "target:final-connection", 7, 8);
        rejects(Arrays.copyOf(valid, valid.length - 1), clock);
        rejects(Arrays.copyOf(valid, valid.length + 1), clock);
        rejects(chainedRecord(44, 42, 1001, 2, 0, 2222, "target:jump-account", "", 7, 8), clock);
        rejects(chainedRecord(45, 42, 1001, 2, 0, 2222, "target:jump-account", "bad chain", 7, 8), clock);
        byte[] unknown = valid.clone();
        unknown[4] = 3;
        rejects(unknown, clock);
        byte[] disguisedLegacy = valid.clone();
        disguisedLegacy[4] = 1;
        rejects(disguisedLegacy, clock);
    }

    @Test public void chainedRoleBindingIncludesChainIdentityNonceAndConnectionBinding() throws Exception {
        Clock clock = new Clock();
        View view = new View();
        String[] chainIdentities = {"chain:first", "chain:second", "chain:first", "chain:first"};
        int[] nonces = {7, 7, 8, 7};
        int[] bindings = {8, 8, 8, 9};
        String[] results = new String[chainIdentities.length];
        for (int index = 0; index < results.length; index++) {
            SshRoleRegistry registry = new SshRoleRegistry(clock);
            try {
                SshRoleContext.Bootstrap bootstrap = new SshRoleContext.Bootstrap(
                        SshRoleContext.Program.JUMP, 1001, 0, "connection_1", "target:jump-account",
                        "example.invalid", 2222, "view_1", filled(nonces[index]),
                        filled(bindings[index]), 30_000, chainIdentities[index]);
                results[index] = registry.issue(bootstrap, view).binding();
            } finally { registry.close(); }
        }
        for (int index = 1; index < results.length; index++) assertFalse(results[0].equals(results[index]));
    }

    @Test public void legacyRecordsRetainImplicitChainIdentity() throws Exception {
        Clock clock = new Clock();
        byte[] wire = record(46, 42, 1001, 1, 0, 22, 30_000, "connection_46",
                "target:user@example.invalid:22", "example.invalid", "view_46", 4, 5);
        SshNativeRoleBootstrap.Decoded decoded = SshNativeRoleBootstrap.decode(wire, clock);
        assertEquals(SshRoleContext.IDENTITY_V1, decoded.bootstrap.identityVersion);
        assertEquals(decoded.bootstrap.targetIdentity, decoded.bootstrap.chainIdentity);
        assertArrayEquals(wire, decoded.canonicalWire());
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        try {
            assertEquals("a6d5d9b8e84670cd48f2dbd82d1a796301dd9f74178369099802a6064367705f",
                    registry.issue(decoded.bootstrap, new View()).binding());
        } finally { registry.close(); }
    }

    @Test public void unissuedChainedRoleRetainsOwnerAcrossRejectedProofAndCleanupRetry() throws Exception {
        Clock clock = new Clock();
        byte[] wire = chainedRecord(47, 42, 1001, 2, 0, 2222, "target:jump-account",
                "target:final-connection", 7, 8);
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        int[] releases = {0};
        boolean[] failRelease = {true};
        SshNativeRoleBootstrap.Unissued pending = SshNativeRoleBootstrap.prepare(
                SshNativeRoleBootstrap.decode(wire, clock).bootstrap, ignored -> wire.clone(),
                ignored -> false, (token, uid) -> {
                    assertEquals(47, token);
                    assertEquals(42, uid);
                    releases[0]++;
                    if (failRelease[0]) throw new IOException("unconfirmed native close");
                });
        try {
            pending.open();
            java.util.concurrent.atomic.AtomicReference<Throwable> foreign =
                    new java.util.concurrent.atomic.AtomicReference<>();
            Thread otherThread = new Thread(() -> {
                try { pending.closeUnissued(); }
                catch (Throwable failure) { foreign.set(failure); }
            });
            otherThread.start();
            otherThread.join();
            assertTrue(foreign.get() instanceof VaultException);
            assertEquals(0, releases[0]);
            try { pending.issue(registry, new View(), clock); fail("unowned v2 role"); }
            catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
            assertEquals(0, registry.size());
            try { pending.closeUnissued(); fail("failed close must remain retryable"); }
            catch (VaultException expected) { assertEquals("SSH_ROLE_REQUIRED", expected.code); }
            failRelease[0] = false;
            pending.closeUnissued();
            pending.closeUnissued();
            assertEquals(2, releases[0]);
        } finally { registry.close(); }
    }

    @Test public void eightJumpsAndTargetRetainNineDistinctBoundRoles() throws Exception {
        Clock clock = new Clock();
        SshRoleRegistry registry = new SshRoleRegistry(clock);
        SshNativeRoleBootstrap.Issued[] roles = new SshNativeRoleBootstrap.Issued[9];
        try {
            assertEquals(9, SshRoleContext.MAX_HOPS);
            for (int hop = 0; hop < roles.length; hop++) {
                int program = hop == 8 ? 1 : 2;
                byte[] wire = record(hop + 1, 42, 1001, program, hop, 2200 + hop, 30_000,
                        "connection_chain", "target:user@example.invalid:22", "example.invalid",
                        "view_chain", hop + 1, 55);
                roles[hop] = SshNativeRoleBootstrap.issue(wire, registry,
                        new View(), clock, decoded -> true);
                assertEquals(hop, roles[hop].role.hop);
                assertEquals(program == 1 ? SshRoleContext.Program.CLIENT : SshRoleContext.Program.JUMP,
                        roles[hop].role.program);
            }
            assertEquals(9, registry.size());
            byte[] invalid = record(10, 42, 1001, 1, 9, 22, 30_000,
                    "connection_chain", "target:user@example.invalid:22", "example.invalid",
                    "view_chain", 10, 55);
            rejects(invalid, clock);
            try {
                registry.issue(new SshRoleContext.Bootstrap(SshRoleContext.Program.CLIENT, 1001, 0,
                        "connection_other", "target:user@example.invalid:22", "example.invalid", 22,
                        "view_other", filled(99), filled(55), 31_000), new View());
                fail("the tenth role must not exceed registry capacity");
            } catch (VaultException expected) {
                assertEquals("SSH_ROLE_BUSY", expected.code);
            }
            registry.release(roles[4].role);
            assertTrue(roles[8].role.active());
            assertEquals(8, registry.size());
        } finally {
            registry.close();
        }
    }

    private static void rejects(byte[] wire, Clock clock) throws Exception {
        try {
            SshNativeRoleBootstrap.decode(wire, clock);
            fail("invalid native bootstrap accepted");
        } catch (VaultException failure) {
            assertEquals("SSH_ROLE_REQUIRED", failure.code);
        }
    }

    private static byte[] record(long token, int uid, int pid, int program, int hop, int port,
            long lifetime, String connectionId, String targetIdentity, String host, String view,
            int nonceValue, int bindingValue) throws IOException {
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream output = new DataOutputStream(bytes);
        output.writeInt(0x43535242);
        output.writeByte(1);
        output.writeByte(program);
        output.writeShort(0);
        output.writeLong(token);
        output.writeInt(pid);
        output.writeInt(uid);
        output.writeInt(hop);
        output.writeInt(port);
        output.writeLong(1_000 + lifetime);
        output.write(filled(nonceValue));
        output.write(filled(bindingValue));
        text(output, connectionId);
        text(output, targetIdentity);
        text(output, host);
        text(output, view);
        output.flush();
        return bytes.toByteArray();
    }

    private static byte[] chainedRecord(long token, int uid, int pid, int program, int hop, int port,
            String targetIdentity, String chainIdentity, int nonceValue, int bindingValue) throws IOException {
        byte[] legacy = record(token, uid, pid, program, hop, port, 30_000, "connection_chain",
                targetIdentity, "example.invalid", "view_chain", nonceValue, bindingValue);
        legacy[4] = 2;
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        DataOutputStream output = new DataOutputStream(bytes);
        output.write(legacy);
        text(output, chainIdentity);
        output.flush();
        return bytes.toByteArray();
    }

    private static void text(DataOutputStream output, String value) throws IOException {
        byte[] bytes = value.getBytes(StandardCharsets.US_ASCII);
        output.writeShort(bytes.length);
        output.write(bytes);
    }

    private static byte[] filled(int value) {
        byte[] bytes = new byte[32];
        Arrays.fill(bytes, (byte)value);
        return bytes;
    }

    private static boolean assertBytes(byte[] actual, int value) {
        assertArrayEquals(filled(value), actual);
        return true;
    }
}
