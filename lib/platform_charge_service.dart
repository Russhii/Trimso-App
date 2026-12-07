import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PlatformChargeInfo {
  final double bookingCharge;
  final int? cityId;
  final String? cityName;
  final int? configId;
  final bool isCitySpecific;

  const PlatformChargeInfo({
    required this.bookingCharge,
    this.cityId,
    this.cityName,
    this.configId,
    this.isCitySpecific = false,
  });

  factory PlatformChargeInfo.fromMap(Map<String, dynamic> map) {
    return PlatformChargeInfo(
      bookingCharge: (map['booking_charge'] as num?)?.toDouble() ?? 15.0,
      cityId: (map['city_id'] as num?)?.toInt(),
      cityName: map['city_name']?.toString(),
      configId: (map['config_id'] as num?)?.toInt(),
      isCitySpecific: map['is_city_specific'] == true,
    );
  }
}

class BookingPriceBreakdown {
  final double serviceAmount;
  final double couponDiscount;
  final double amountPayableToSalon;
  final double platformBookingCharge;
  final double totalBookingAmount;
  final String? platformChargeCity;
  final int? platformChargeConfigId;

  const BookingPriceBreakdown({
    required this.serviceAmount,
    required this.couponDiscount,
    required this.amountPayableToSalon,
    required this.platformBookingCharge,
    required this.totalBookingAmount,
    this.platformChargeCity,
    this.platformChargeConfigId,
  });
}

class CityPlatformChargeRecord {
  final int id;
  final int cityId;
  final String cityName;
  final String normalizedName;
  final String? state;
  final String? country;
  final double bookingCharge;
  final bool isActive;

  const CityPlatformChargeRecord({
    required this.id,
    required this.cityId,
    required this.cityName,
    required this.normalizedName,
    this.state,
    this.country,
    required this.bookingCharge,
    required this.isActive,
  });

  factory CityPlatformChargeRecord.fromMap(Map<String, dynamic> map) {
    final city = map['cities'] as Map<String, dynamic>? ?? {};
    return CityPlatformChargeRecord(
      id: (map['id'] as num).toInt(),
      cityId: (map['city_id'] as num).toInt(),
      cityName: city['name']?.toString() ?? 'Unknown',
      normalizedName: city['normalized_name']?.toString() ?? '',
      state: city['state']?.toString(),
      country: city['country']?.toString(),
      bookingCharge: (map['booking_charge'] as num?)?.toDouble() ?? 15.0,
      isActive: map['is_active'] != false,
    );
  }
}

class PlatformChargeService {
  PlatformChargeService._();
  static final PlatformChargeService instance = PlatformChargeService._();

  static const double fallbackDefaultCharge = 15.0;
  final SupabaseClient _client = Supabase.instance.client;

  /// Normalizes a raw city string so "Pune", "pune", "PUNE", "Pune City",
  /// and "Pune, Maharashtra" all resolve to "pune".
  static String normalizeCityName(String raw) {
    var clean = raw.trim().toLowerCase();
    if (clean.isEmpty) return '';
    if (clean.contains(',')) {
      clean = clean.split(',').first.trim();
    }
    clean = clean.replaceAll(RegExp(r'\s+(city|district)$', caseSensitive: false), '');
    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
    return clean;
  }

  /// Formats a normalized or raw city name for display (Title Case).
  static String formatCityDisplayName(String raw) {
    final norm = normalizeCityName(raw);
    if (norm.isEmpty) return '';
    return norm
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
  }

  /// Extracts a best-effort city name from a free-text address if geocoder
  /// metadata was not provided (e.g. "Baner Road, Pune, Maharashtra").
  static String? extractCityFromAddress(String address) {
    final trimmed = address.trim();
    if (trimmed.isEmpty) return null;

    final parts = trimmed
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return null;

    // Strip pure numeric pin/postal codes from the end
    final filtered = parts
        .where((p) => !RegExp(r'^\d{5,6}$').hasMatch(p))
        .toList();
    if (filtered.isEmpty) return null;

    // Common format from MapPickerPage: "house, road, neighbourhood, suburb, city, postcode"
    // or "Baner Road, Pune, Maharashtra" -> pick the city segment.
    if (filtered.length >= 3) {
      final last = filtered.last.toLowerCase();
      if (last == 'india' && filtered.length >= 4) {
        return formatCityDisplayName(filtered[filtered.length - 3]);
      }
      // If last segment is likely a state name or country, pick second-to-last
      const commonStates = {
        'maharashtra',
        'karnataka',
        'delhi',
        'telangana',
        'tamil nadu',
        'gujarat',
        'rajasthan',
        'west bengal',
        'uttar pradesh',
        'madhya pradesh',
        'kerala',
        'punjab',
        'haryana',
        'bihar',
        'odisha',
        'goa',
      };
      if (commonStates.contains(last)) {
        return formatCityDisplayName(filtered[filtered.length - 2]);
      }
      return formatCityDisplayName(filtered.last);
    }

    if (filtered.length == 2) {
      return formatCityDisplayName(filtered.last);
    }

    return formatCityDisplayName(filtered.first);
  }

  /// Single source of truth for booking price calculation.
  /// Coupon discount applies to the service amount only; platform booking
  /// charge is kept separate and never discounted.
  static BookingPriceBreakdown calculateBookingBreakdown({
    required double serviceAmount,
    required double appliedDiscount,
    required double platformBookingCharge,
    String? platformChargeCity,
    int? platformChargeConfigId,
  }) {
    final double safeServiceAmount = serviceAmount < 0 ? 0.0 : serviceAmount;
    final double effectiveDiscount = appliedDiscount > safeServiceAmount
        ? safeServiceAmount
        : (appliedDiscount < 0 ? 0.0 : appliedDiscount);
    final double payableToSalon =
        double.parse((safeServiceAmount - effectiveDiscount).toStringAsFixed(2));
    final double safePlatformCharge = safeServiceAmount > 0
        ? (platformBookingCharge < 0 ? 0.0 : platformBookingCharge)
        : 0.0;
    final double totalBookingAmount =
        double.parse((payableToSalon + safePlatformCharge).toStringAsFixed(2));

    return BookingPriceBreakdown(
      serviceAmount: double.parse(safeServiceAmount.toStringAsFixed(2)),
      couponDiscount: double.parse(effectiveDiscount.toStringAsFixed(2)),
      amountPayableToSalon: payableToSalon,
      platformBookingCharge: double.parse(safePlatformCharge.toStringAsFixed(2)),
      totalBookingAmount: totalBookingAmount,
      platformChargeCity: platformChargeCity,
      platformChargeConfigId: platformChargeConfigId,
    );
  }

  /// Fetches the authoritative platform booking charge for a salon from Supabase.
  Future<PlatformChargeInfo> fetchPlatformChargeForSalon(dynamic salonId) async {
    final int? parsedSalonId = int.tryParse(salonId.toString());
    if (parsedSalonId != null) {
      try {
        final res = await _client.rpc(
          'get_platform_booking_charge',
          params: {'p_salon_id': parsedSalonId},
        );
        if (res is Map) {
          return PlatformChargeInfo.fromMap(Map<String, dynamic>.from(res));
        }
      } catch (e) {
        debugPrint('[PlatformChargeService] RPC get_platform_booking_charge fallback: $e');
      }
    }

    // Fallback to reading platform_settings directly
    final defaultCharge = await fetchDefaultBookingCharge();
    return PlatformChargeInfo(
      bookingCharge: defaultCharge,
      isCitySpecific: false,
    );
  }

  Future<double> fetchDefaultBookingCharge() async {
    try {
      final row = await _client
          .from('platform_settings')
          .select('default_booking_charge')
          .order('id', ascending: true)
          .limit(1)
          .maybeSingle();
      if (row != null && row['default_booking_charge'] != null) {
        return (row['default_booking_charge'] as num).toDouble();
      }
    } catch (e) {
      debugPrint('[PlatformChargeService] fetchDefaultBookingCharge error: $e');
    }
    return fallbackDefaultCharge;
  }

  /// Resolves or creates a normalized city row and returns its city_id.
  Future<int?> resolveOrCreateCityId({
    required String cityName,
    String? state,
    String country = 'India',
  }) async {
    final norm = normalizeCityName(cityName);
    if (norm.isEmpty) return null;

    try {
      final res = await _client.rpc(
        'resolve_salon_city',
        params: {
          'p_city_name': cityName.trim(),
          'p_state': state?.trim(),
          'p_country': country.trim().isEmpty ? 'India' : country.trim(),
        },
      );
      if (res != null) {
        return int.tryParse(res.toString());
      }
    } catch (e) {
      debugPrint('[PlatformChargeService] resolveOrCreateCityId error: $e');
    }
    return null;
  }

  Future<String?> fetchCityNameById(int cityId) async {
    try {
      final row = await _client
          .from('cities')
          .select('name')
          .eq('id', cityId)
          .maybeSingle();
      return row?['name']?.toString();
    } catch (e) {
      debugPrint('[PlatformChargeService] fetchCityNameById error: $e');
      return null;
    }
  }

  // ====================================================================
  // ADMIN OPERATIONS (Secured by admin SECURITY DEFINER RPCs & RLS)
  // ====================================================================

  Future<List<CityPlatformChargeRecord>> fetchCityPlatformCharges() async {
    final res = await _client
        .from('city_platform_charges')
        .select('id, city_id, booking_charge, is_active, cities(id, name, normalized_name, state, country)')
        .order('id', ascending: true);

    return (res as List)
        .map((row) => CityPlatformChargeRecord.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<void> updateDefaultBookingCharge(double charge) async {
    await _client.rpc(
      'admin_update_default_platform_charge',
      params: {'p_charge': charge},
    );
  }

  Future<void> upsertCityPlatformCharge({
    required String cityName,
    String? state,
    String country = 'India',
    required double bookingCharge,
    bool isActive = true,
  }) async {
    await _client.rpc(
      'admin_upsert_city_platform_charge',
      params: {
        'p_city_name': cityName.trim(),
        'p_state': state?.trim(),
        'p_country': country.trim().isEmpty ? 'India' : country.trim(),
        'p_booking_charge': bookingCharge,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> toggleCityPlatformCharge({
    required int configId,
    required bool isActive,
  }) async {
    await _client.rpc(
      'admin_toggle_city_platform_charge',
      params: {
        'p_config_id': configId,
        'p_is_active': isActive,
      },
    );
  }

  Future<void> deleteCityPlatformCharge(int configId) async {
    await _client.rpc(
      'admin_delete_city_platform_charge',
      params: {'p_config_id': configId},
    );
  }
}
