package android.hardware.camera2;

public class CameraAccessException extends Exception {
    private final int reason;

    public CameraAccessException(int reason) {
        this.reason = reason;
    }

    public int getReason() {
        return reason;
    }
}
