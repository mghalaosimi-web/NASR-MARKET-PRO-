/// Stable product identity is code-owned and is not customer-editable.
class ProductIdentity {
  const ProductIdentity._();
  static const id = 'nasr-market-pro';
  static const name = 'NASR MARKET PRO';
  static const protocolVersion = 1;
}

/// Customer-facing identity only. It never carries or mutates license claims.
class CustomerBrand {
  const CustomerBrand({
    this.schemaVersion = 1,
    this.displayName = '',
    this.tagline = '',
    this.receiptFooter = '',
    this.primaryColor = '#1B4FD8',
    this.accentColor = '#FF7A1A',
  });

  final int schemaVersion;
  final String displayName;
  final String tagline;
  final String receiptFooter;
  final String primaryColor;
  final String accentColor;

  factory CustomerBrand.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'];
    // Missing version is the legacy format; unknown explicit versions fail closed.
    if (version != null && version != 1) return const CustomerBrand();
    String text(String key, String fallback, int max) {
      final value = json[key];
      if (value is! String || value.length > max) return fallback;
      return value;
    }
    String color(String key, String fallback) {
      final value = json[key];
      return value is String && RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(value) ? value : fallback;
    }
    return CustomerBrand(
      schemaVersion: 1,
      displayName: text('displayName', '', 120),
      tagline: text('tagline', '', 180),
      receiptFooter: text('receiptFooter', '', 300),
      primaryColor: color('primaryColor', '#1B4FD8'),
      accentColor: color('accentColor', '#FF7A1A'),
    );
  }

  String effectiveDisplayName(String legacyName) =>
      displayName.trim().isEmpty ? legacyName : displayName;

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'displayName': displayName,
    'tagline': tagline,
    'receiptFooter': receiptFooter,
    'primaryColor': primaryColor,
    'accentColor': accentColor,
  };
}

/// License identity is deliberately a separate immutable view of existing license data.
/// This type does not issue, verify, sign, or persist licenses.
class LicenseIdentity {
  const LicenseIdentity({required this.licenseId, required this.boundDevice});
  final String licenseId;
  final String boundDevice;
}
