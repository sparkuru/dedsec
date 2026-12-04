package im.majo.ctos;

/** Opens one authenticated native session per accepted local-forward connection. */
final class SshNativeForwardChannels implements SshLocalForwardService.Channels {
    interface Sessions { SshNativeSession open() throws Exception; }
    private final Sessions sessions;

    SshNativeForwardChannels(Sessions sessions) {
        if (sessions == null) throw new IllegalArgumentException("A forward session factory is required");
        this.sessions = sessions;
    }

    @Override public SshLocalForwardService.Channel open(String host, int port) throws Exception {
        return new SshNativeForwardChannel(sessions.open(), host, port);
    }
}
