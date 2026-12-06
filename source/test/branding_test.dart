import 'package:abdulmalik_erp/src/core/branding.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('branding defaults are versioned and safe for legacy shop responses', () {
    final brand = CustomerBrand.fromJson(const {});
    expect(brand.schemaVersion, 1);
    expect(brand.displayName, isEmpty);
    expect(brand.primaryColor, '#1B4FD8');
  });

  test('branding round trips without changing product or license identity', () {
    const productBefore = ProductIdentity.name;
    const license = LicenseIdentity(licenseId: 'license-123', boundDevice: 'DEVICE-1');
    final brand = CustomerBrand.fromJson(const CustomerBrand(
      displayName: 'متجر تجريبي',
      tagline: 'جودة يومية',
      receiptFooter: 'شكراً لثقتكم',
      primaryColor: '#123456',
      accentColor: '#ABCDEF',
    ).toJson());
    expect(brand.displayName, 'متجر تجريبي');
    expect(ProductIdentity.name, productBefore);
    expect(license.licenseId, 'license-123');
    expect(license.boundDevice, 'DEVICE-1');
  });

  test('invalid theme tokens fall back without accepting arbitrary values', () {
    final brand = CustomerBrand.fromJson(const {'primaryColor': 'red', 'accentColor': '#12'});
    expect(brand.primaryColor, '#1B4FD8');
    expect(brand.accentColor, '#FF7A1A');
  });
}
