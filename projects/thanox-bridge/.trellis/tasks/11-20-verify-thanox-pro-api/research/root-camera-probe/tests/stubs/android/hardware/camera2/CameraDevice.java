package android.hardware.camera2;

public abstract class CameraDevice {
    public abstract void close();

    public abstract static class StateCallback {
        public abstract void onOpened(CameraDevice device);
        public abstract void onDisconnected(CameraDevice device);
        public abstract void onError(CameraDevice device, int error);
        public void onClosed(CameraDevice device) {}
    }
}
