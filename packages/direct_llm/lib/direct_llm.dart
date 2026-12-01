/// Talking to a model endpoint directly, with no Harness Host in between.
///
/// This is deliberately a *chat* client, not an agent: the endpoint can only
/// return text (and ask for tool calls nobody executes). Everything an agent
/// gives you — a sandbox, a session log, subagents, approvals — is absent here
/// and is not emulated.
///
/// The wire format is OpenAI-compatible, which is what makes a configurable base
/// URL worthwhile: DeepSeek, or any other compatible gateway, works.
library;

export 'src/client.dart' show ChatSource, DirectLlmClient;
export 'src/config.dart';
export 'src/errors.dart';
export 'src/messages.dart';
export 'src/sse.dart';
export 'src/stream_events.dart';
