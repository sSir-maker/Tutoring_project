class PriceEstimate {
  final int subjectId;
  final int baseHourlyCents;
  final double surgeMultiplier;
  final int modeSurchargePct;
  final int hourlyCents;
  final int estimatedTotalCents;
  final double scarcityIndex;
  final int supplyCount;
  final int demandCount;
  final String currency;

  PriceEstimate({
    required this.subjectId,
    required this.baseHourlyCents,
    required this.surgeMultiplier,
    required this.modeSurchargePct,
    required this.hourlyCents,
    required this.estimatedTotalCents,
    required this.scarcityIndex,
    required this.supplyCount,
    required this.demandCount,
    required this.currency,
  });

  factory PriceEstimate.fromJson(Map<String, dynamic> j) => PriceEstimate(
    subjectId: j['subject_id'],
    baseHourlyCents: j['base_hourly_cents'],
    surgeMultiplier: (j['surge_multiplier'] as num).toDouble(),
    modeSurchargePct: j['mode_surcharge_pct'],
    hourlyCents: j['hourly_cents'],
    estimatedTotalCents: j['estimated_total_cents'],
    scarcityIndex: (j['scarcity_index'] as num).toDouble(),
    supplyCount: j['supply_count'],
    demandCount: j['demand_count'],
    currency: j['currency'],
  );
  String get hourlyFormatted => (hourlyCents / 100).toStringAsFixed(2);
  String get totalFormatted  => (estimatedTotalCents / 100).toStringAsFixed(2);
}
