class CreateIntentResp {
  final String clientSecret;
  final String paymentIntentId;
  final int amountCents;
  final String currency;

  CreateIntentResp({
    required this.clientSecret,
    required this.paymentIntentId,
    required this.amountCents,
    required this.currency,
  });

  factory CreateIntentResp.fromJson(Map<String, dynamic> j) => CreateIntentResp(
    clientSecret: j['client_secret'] as String,
    paymentIntentId: j['payment_intent_id'] as String,
    amountCents: (j['amount_cents'] as num).toInt(),
    currency: (j['currency'] as String).toLowerCase(),
  );
}
