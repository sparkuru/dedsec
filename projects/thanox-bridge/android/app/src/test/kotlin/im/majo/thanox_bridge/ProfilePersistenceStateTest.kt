package im.majo.thanox_bridge

import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

class ProfilePersistenceStateTest {
    @Test
    fun failedCommitStaysUncertainUntilACommitSucceeds() {
        val state = ProfilePersistenceState()
        assertFalse(state.uncertain)

        assertThrows(IllegalStateException::class.java) { state.commit { false } }
        assertTrue(state.uncertain)

        state.commit { true }
        assertFalse(state.uncertain)
    }

    @Test
    fun thrownCommitRemainsUncertainForTheLifeOfTheState() {
        val state = ProfilePersistenceState()
        assertThrows(IllegalArgumentException::class.java) {
            state.commit { throw IllegalArgumentException("write failed") }
        }
        assertTrue(state.uncertain)
        assertFalse(ProfilePersistenceState().uncertain)
    }
}
