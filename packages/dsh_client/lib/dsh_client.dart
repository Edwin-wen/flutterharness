/// Pure-Dart client for the DeepSeek Harness Host API.
///
/// Deliberately free of Flutter imports: this package runs under plain `dart`
/// so the protocol layer can be tested in CI without an emulator, simulator, or
/// device. The Flutter app depends on it; it never depends on the app.
///
/// ## Layering
///
/// ```
/// DshClient          pairing, connection lifecycle, re-pair on socket loss
///  ├─ UnaryRpc      POST /api/<ns>/<method>, envelope correlation
///  └─ MuxConnection one WebSocket carrying every logical stream
/// ```
///
/// ## What callers must know
///
///  * A paired cookie is spent by the socket it authorized. Any socket loss
///    requires [DshClient.reconnect], which re-runs the token exchange.
///  * `403` means the Host's trust fence rejected the authority, not that the
///    token was wrong. The fix is on the Host (`--trusted-host`).
///  * `401` means the token or cookie was refused. Harness has no logout; the
///    only recovery is pairing again.
library;

export 'src/client.dart'
    show HostConnectionState, DshClient, LaunchTokenProvider;
export 'src/errors.dart'
    show
        DshAuthError,
        DshException,
        DshProtocolError,
        DshRemoteError,
        DshTransportError,
        DshTrustError;
export 'src/transport/auth.dart'
    show
        HostAuthority,
        HostSession,
        decodeJsonObject,
        exchangeLaunchToken,
        parseLaunchUrl;
export 'src/transport/envelope.dart' show RpcEnvelope, RpcId, encodeClientRequest;
export 'src/transport/mux.dart'
    show
        ConnectionInteractions,
        MuxCancel,
        MuxClientFrame,
        MuxEnd,
        MuxEndFrame,
        MuxErrorFrame,
        MuxItem,
        MuxItemFrame,
        MuxOpen,
        MuxServerFrame,
        RemoteStream,
        remoteEventResultEndpoint,
        remoteEventStreamEndpoint,
        remoteStreamMuxPath;
export 'src/transport/mux_connection.dart' show MuxConnection;
export 'src/transport/unary_rpc.dart' show RpcCaller, UnaryRpc;
export 'src/models/session.dart'
    show
        AssistantStreamAttempt,
        AssistantStreamBaseline,
        SessionAddress,
        SessionAssistantStreamFrame,
        SessionEventFrame,
        SessionFollowFrame,
        SessionSnapshot,
        SessionSnapshotFrame,
        SessionSummary,
        SessionWireEvent,
        SessionWireHeader,
        SubagentMode,
        asJsonObject,
        buildFollowRequest,
        decodeSessionList;
export 'src/session/transcript.dart'
    show
        AssistantEntry,
        ContextEntry,
        FileBlock,
        ImageBlock,
        LiveAssistant,
        LiveBlock,
        MessageBlock,
        NoticeEntry,
        ReasoningBlock,
        TextBlock,
        ToolCallBlock,
        ToolResult,
        Transcript,
        TranscriptEntry,
        TranscriptSignal,
        UnknownBlock,
        UserEntry,
        tryDecodeJson,
        tryDecodeJsonObject;
export 'src/models/interaction.dart'
    show
        ApprovalOutcome,
        ApprovalRequest,
        QuestionAnswer,
        QuestionIntent,
        QuestionItem,
        QuestionOption,
        RemoteEventCancelled,
        RemoteEventEmit,
        RemoteEventFrame,
        RemoteEventInvocation,
        RemoteEventReady,
        RemoteEventReadyFrame,
        RemoteEventReply,
        UserQuestion,
        buildEventResultArgs,
        buildQuestionReply;
