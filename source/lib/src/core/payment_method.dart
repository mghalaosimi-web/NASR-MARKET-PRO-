/// Payment channels used by sales, customer collections and supplier settlements.
enum PaymentMethod {
  cash('نقداً'),
  vodafoneCash('فودافون كاش'),
  instapay('إنستاباي'),
  card('فيزا'),
  other('أخرى');

  const PaymentMethod(this.label);
  final String label;

  static PaymentMethod parse(String? value) =>
      values.firstWhere((method) => method.name == value, orElse: () => cash);
}
