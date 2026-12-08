/// Per-million-token prices in USD, used to estimate cost when the agent does
/// not send one. For a subscription plan this is the API-equivalent cost, not
/// what is actually billed.
///
/// Source: Anthropic API pricing, December 2026. Update here when it changes.
class ModelPrice {
  const ModelPrice({required this.inputPerMTok, required this.outputPerMTok});

  final double inputPerMTok;
  final double outputPerMTok;

  double cost(int inputTokens, int outputTokens) =>
      inputTokens / 1e6 * inputPerMTok + outputTokens / 1e6 * outputPerMTok;
}

abstract final class ModelPricing {
  static const Map<String, ModelPrice> table = {
    'claude-fable-5-1': ModelPrice(inputPerMTok: 10, outputPerMTok: 50),
    'claude-opus-5-5': ModelPrice(inputPerMTok: 4, outputPerMTok: 20),
    'claude-sonnet-5-5': ModelPrice(inputPerMTok: 2, outputPerMTok: 10),
    'claude-haiku-5-5': ModelPrice(inputPerMTok: 0.10, outputPerMTok: 0.50),
  };

  static const defaultModel = 'claude-opus-5-5';

  /// Falls back to the default model's price for unknown ids.
  static ModelPrice of(String model) => table[model] ?? table[defaultModel]!;

  /// `claude-opus-5-5` -> `Opus 5.5`.
  static String displayName(String model) {
    final parts = model.replaceFirst('claude-', '').split('-');
    if (parts.isEmpty) return model;
    final name = parts.first[0].toUpperCase() + parts.first.substring(1);
    final version = parts.skip(1).join('.');
    return version.isEmpty ? name : '$name $version';
  }
}
