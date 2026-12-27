/// LLM client layer (barrel). Split by concern under `llm/`:
/// cancellation, streaming parse, provider pool + failover, API errors,
/// per-provider adaptation, model listing and the wire format.
library;

export 'llm/api_errors.dart';
export 'llm/cancel_token.dart';
export 'llm/context_compact.dart';
export 'llm/models_api.dart';
export 'llm/provider_adapt.dart';
export 'llm/provider_pool.dart';
export 'llm/stream_parse.dart';
export 'llm/wire_format.dart';
export 'llm/neon_auto.dart';
export 'llm/neon_free.dart';
