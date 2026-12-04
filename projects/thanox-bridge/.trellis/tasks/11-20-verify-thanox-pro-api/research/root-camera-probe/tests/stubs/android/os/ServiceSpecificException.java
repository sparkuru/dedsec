package android.os;

public class ServiceSpecificException extends RuntimeException {
    public final int errorCode;
    private final Runnable messageAction;

    public ServiceSpecificException(int errorCode, String message) {
        this(errorCode, message, null);
    }

    public ServiceSpecificException(int errorCode, String message, Runnable messageAction) {
        super(message);
        this.errorCode = errorCode;
        this.messageAction = messageAction;
    }

    @Override
    public String getMessage() {
        if (messageAction != null) messageAction.run();
        return super.getMessage();
    }
}
