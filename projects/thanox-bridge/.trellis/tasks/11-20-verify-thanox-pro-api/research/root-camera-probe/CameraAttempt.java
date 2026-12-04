package im.majo.thanoxbridge.test.rootcamera20261202;

import android.content.Context;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.CameraManager;
import android.os.Handler;
import android.os.HandlerThread;

import org.json.JSONObject;

import java.lang.ref.WeakReference;
import java.util.Arrays;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.BooleanSupplier;

/** A bounded open/close only. It never creates a capture session. */
final class CameraAttempt {
    interface LateResult {
        void onLateResult(JSONObject result);
    }

    private static final long TIMEOUT_SECONDS = 12;
    private static final AtomicBoolean DIAGNOSTIC_IN_FLIGHT = new AtomicBoolean();
    private final Object lock = new Object();
    private final CountDownLatch settledLatch = new CountDownLatch(1);
    private final HandlerThread callbackThread = new HandlerThread("CameraProbeCallback");
    private final Context context;
    private final String requestedCamera;
    private final LateResult lateResult;
    private final BooleanSupplier canOpen;
    private final long timeoutMillis;
    private String cameraId = "unknown";
    private String event = "pending";
    private String detail = "none";
    private boolean openCallReturned;
    private boolean openInvoked;
    private String callException = "none";
    private String callExceptionDetail = "none";
    private Integer serviceSpecificCauseCode;
    private String serviceSpecificMessageMarker = "not_available";
    private boolean openedCallback;
    private boolean closedCallback;
    private boolean terminalCallback;
    private boolean settled;
    private boolean waitEnded;

    CameraAttempt(Context context, String requestedCamera, LateResult lateResult) {
        this(context, requestedCamera, lateResult, () -> true,
                TimeUnit.SECONDS.toMillis(TIMEOUT_SECONDS));
    }

    CameraAttempt(Context context, String requestedCamera, LateResult lateResult, long timeoutMillis) {
        this(context, requestedCamera, lateResult, () -> true, timeoutMillis);
    }

    CameraAttempt(Context context, String requestedCamera, LateResult lateResult,
            BooleanSupplier canOpen) {
        this(context, requestedCamera, lateResult, canOpen,
                TimeUnit.SECONDS.toMillis(TIMEOUT_SECONDS));
    }

    CameraAttempt(Context context, String requestedCamera, LateResult lateResult,
            BooleanSupplier canOpen, long timeoutMillis) {
        if (timeoutMillis <= 0) throw new IllegalArgumentException("invalid timeout");
        if (canOpen == null) throw new IllegalArgumentException("missing precondition");
        this.context = context;
        this.requestedCamera = requestedCamera;
        this.lateResult = lateResult;
        this.canOpen = canOpen;
        this.timeoutMillis = timeoutMillis;
    }

    JSONObject run() throws Exception {
        callbackThread.start();
        Handler handler = new Handler(callbackThread.getLooper());
        Thread worker = new Thread(() -> open(handler), "CameraProbeOpen");
        worker.setDaemon(true);
        worker.start();
        boolean finished;
        try {
            finished = settledLatch.await(timeoutMillis, TimeUnit.MILLISECONDS);
        } catch (InterruptedException error) {
            Thread.currentThread().interrupt();
            synchronized (lock) {
                waitEnded = true;
                if (settled) reportLateResultLocked();
            }
            throw error;
        }
        synchronized (lock) {
            if (!finished && !settled) {
                waitEnded = true;
                return snapshotLocked(true);
            }
            return snapshotLocked(false);
        }
    }

    boolean awaitSettled(long seconds) throws InterruptedException {
        return settledLatch.await(seconds, TimeUnit.SECONDS);
    }

    private void open(Handler handler) {
        SecurityException diagnosticError = null;
        try {
            CameraManager manager = (CameraManager) context.getSystemService(Context.CAMERA_SERVICE);
            if (manager == null) {
                finishWithoutDevice("manager_unavailable", "camera service unavailable");
                return;
            }
            String[] ids = manager.getCameraIdList();
            Arrays.sort(ids);
            if (ids.length == 0) {
                finishWithoutDevice("no_camera", "no camera IDs reported");
                return;
            }
            String selected = requestedCamera == null ? ids[0] : requestedCamera;
            if (!Arrays.asList(ids).contains(selected)) {
                finishWithoutDevice("camera_unavailable", "requested camera ID not reported");
                return;
            }
            if (!canOpen.getAsBoolean()) {
                finishWithoutDevice("precondition_failed", "opening conditions changed");
                return;
            }
            synchronized (lock) {
                if (waitEnded) {
                    event = "open_not_admitted";
                    detail = "wait ended during preflight";
                    terminalCallback = true;
                    return;
                }
                cameraId = selected;
                openInvoked = true;
            }
            manager.openCamera(selected, new CameraDevice.StateCallback() {
                @Override
                public void onOpened(CameraDevice device) {
                    synchronized (lock) {
                        openedCallback = true;
                        event = "on_opened";
                    }
                    close(device);
                }

                @Override
                public void onDisconnected(CameraDevice device) {
                    synchronized (lock) { event = "on_disconnected"; }
                    close(device);
                }

                @Override
                public void onError(CameraDevice device, int error) {
                    synchronized (lock) {
                        event = "on_error";
                        detail = "camera_error=" + error;
                    }
                    close(device);
                }

                @Override
                public void onClosed(CameraDevice device) {
                    synchronized (lock) {
                        closedCallback = true;
                        terminalCallback = true;
                        maybeSettleLocked();
                    }
                }
            }, handler);
        } catch (SecurityException error) {
            finishException("security_exception", error.getClass().getName());
            diagnosticError = error;
        } catch (CameraAccessException error) {
            finishException("camera_access_exception", "reason=" + error.getReason());
        } catch (Throwable error) {
            finishException("environment_error", error.getClass().getName());
        } finally {
            synchronized (lock) {
                openCallReturned = true;
                maybeSettleLocked();
            }
        }
        if (diagnosticError != null) startDiagnostic(diagnosticError);
    }

    private void close(CameraDevice device) {
        try {
            device.close();
        } catch (Throwable error) {
            synchronized (lock) {
                event = "close_exception";
                detail = error.getClass().getName();
                // No close callback is assumed. Keep the handler alive for a late one.
            }
        }
    }

    private void finishWithoutDevice(String newEvent, String newDetail) {
        synchronized (lock) {
            event = newEvent;
            detail = newDetail;
            terminalCallback = true;
        }
    }

    private void finishException(String newEvent, String newDetail) {
        synchronized (lock) {
            callException = newEvent;
            callExceptionDetail = newDetail;
            if (!terminalCallback) {
                event = newEvent;
                detail = newDetail;
            }
            // openCamera can both throw and dispatch an error/disconnect
            // callback. Once invoked, only a close callback settles it.
            if (!openInvoked) terminalCallback = true;
        }
    }

    private void startDiagnostic(SecurityException error) {
        if (!DIAGNOSTIC_IN_FLIGHT.compareAndSet(false, true)) return;
        try {
            WeakReference<CameraAttempt> reference = new WeakReference<>(this);
            Thread diagnostic = newDiagnosticThread(reference, error);
            diagnostic.setDaemon(true);
            diagnostic.start();
        } catch (Throwable ignored) {
            DIAGNOSTIC_IN_FLIGHT.set(false);
        }
    }

    private static Thread newDiagnosticThread(WeakReference<CameraAttempt> reference,
            SecurityException error) {
        return new Thread(() -> collectDiagnostic(reference, error), "CameraProbeDiagnostic");
    }

    private static void collectDiagnostic(WeakReference<CameraAttempt> reference,
            SecurityException error) {
        try {
            Integer causeCode = null;
            String marker = "not_available";
            try {
                Throwable cause = error.getCause();
                if (cause != null && cause.getClass().getName()
                        .equals("android.os.ServiceSpecificException")) {
                    Class<?> serviceException = Class.forName("android.os.ServiceSpecificException");
                    if (cause.getClass() == serviceException) {
                        causeCode = serviceException.getField("errorCode").getInt(cause);
                        marker = messageMarker(cause.getMessage());
                    }
                }
            } catch (Throwable ignored) {
                causeCode = null;
                marker = "not_available";
            }
            CameraAttempt attempt = reference.get();
            if (attempt != null) {
                synchronized (attempt.lock) {
                    attempt.serviceSpecificCauseCode = causeCode;
                    attempt.serviceSpecificMessageMarker = marker;
                }
            }
        } finally {
            DIAGNOSTIC_IN_FLIGHT.set(false);
        }
    }

    private static String messageMarker(String message) {
        if (message == null) return "not_available";
        if (message.length() > 1024) return "message_too_long";
        if (message.contains("cannot open camera")
                && message.contains("without camera permission")) return "validation_text";
        if (message.contains("No permission to open camera")) return "initialization_text";
        if (message.contains("Cannot change the priority of a client")
                && message.contains("without SYSTEM_CAMERA permissions")) return "priority_text";
        return "other";
    }

    private void maybeSettleLocked() {
        if (settled || !openCallReturned || !terminalCallback) return;
        settled = true;
        if (waitEnded) reportLateResultLocked();
        settledLatch.countDown();
        callbackThread.quitSafely();
    }

    private void reportLateResultLocked() {
        if (lateResult != null) {
            try {
                lateResult.onLateResult(snapshotLocked(false));
            } catch (Exception ignored) {
                // The result sink is diagnostic only; resource release is unaffected.
            }
        }
    }

    private JSONObject snapshotLocked(boolean timeout) throws Exception {
        JSONObject result = new JSONObject();
        result.put("outcome", timeout ? "timeout" : event);
        result.put("detail", detail);
        result.put("requested_camera_id", requestedCamera == null ? JSONObject.NULL : requestedCamera);
        result.put("camera_id", cameraId);
        result.put("open_invoked", openInvoked);
        result.put("open_call_returned", openCallReturned);
        result.put("call_exception", callException);
        result.put("call_exception_detail", callExceptionDetail);
        result.put("service_specific_cause_code",
                serviceSpecificCauseCode == null ? JSONObject.NULL : serviceSpecificCauseCode);
        result.put("service_specific_message_marker", serviceSpecificMessageMarker);
        result.put("on_opened", openedCallback);
        result.put("on_closed", closedCallback);
        result.put("request_settled", settled);
        result.put("resource_state", settled ? "no_outstanding_client_callback" : "unconfirmed");
        result.put("capture_session", "not_attempted");
        return result;
    }
}
