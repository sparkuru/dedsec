package im.majo.thanoxbridge.test.rootcamera20261202;

/** Only associate an ActivityManager result with this exact process. */
final class ProcessImportance {
    private ProcessImportance() {}

    static boolean isObserved(int returnedPid, int returnedUid, int selfPid, int selfUid) {
        return returnedPid > 0 && returnedPid == selfPid && returnedUid == selfUid;
    }
}
