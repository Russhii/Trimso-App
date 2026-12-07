import 'package:flutter_test/flutter_test.dart';
import 'package:Trimso/platform_charge_service.dart';

void main() {
  group('City Normalization & Extraction', () {
    test('normalizes case, whitespace, state suffix, and City suffix', () {
      expect(PlatformChargeService.normalizeCityName('Pune'), 'pune');
      expect(PlatformChargeService.normalizeCityName('pune'), 'pune');
      expect(PlatformChargeService.normalizeCityName('PUNE'), 'pune');
      expect(PlatformChargeService.normalizeCityName('Pune, Maharashtra'), 'pune');
      expect(PlatformChargeService.normalizeCityName('Pune City'), 'pune');
      expect(PlatformChargeService.normalizeCityName('  Navi   Mumbai  '), 'navi mumbai');
    });

    test('extracts city from typical salon addresses', () {
      expect(
        PlatformChargeService.extractCityFromAddress('Baner Road, Pune, Maharashtra'),
        'Pune',
      );
      expect(
        PlatformChargeService.extractCityFromAddress('12, MG Road, Mumbai, 400001'),
        'Mumbai',
      );
    });
  });

  group('BookingPriceBreakdown Calculation', () {
    test('separates salon payable from platform booking charge with coupon', () {
      final breakdown = PlatformChargeService.calculateBookingBreakdown(
        serviceAmount: 450,
        appliedDiscount: 50,
        platformBookingCharge: 15,
        platformChargeCity: 'Pune',
        platformChargeConfigId: 1,
      );

      expect(breakdown.serviceAmount, 450);
      expect(breakdown.couponDiscount, 50);
      expect(breakdown.amountPayableToSalon, 400);
      expect(breakdown.platformBookingCharge, 15);
      expect(breakdown.totalBookingAmount, 415);
      expect(breakdown.platformChargeCity, 'Pune');
      expect(breakdown.platformChargeConfigId, 1);
    });

    test('never discounts platform booking charge even when coupon exceeds service amount', () {
      final breakdown = PlatformChargeService.calculateBookingBreakdown(
        serviceAmount: 300,
        appliedDiscount: 500,
        platformBookingCharge: 20,
        platformChargeCity: 'Mumbai',
      );

      expect(breakdown.couponDiscount, 300);
      expect(breakdown.amountPayableToSalon, 0);
      expect(breakdown.platformBookingCharge, 20);
      expect(breakdown.totalBookingAmount, 20);
    });
  });
}
