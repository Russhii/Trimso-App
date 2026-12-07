import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _kCacheKeyPrefix = 'cached_salon_list_v2';
const _kCacheTtlMs = 15 * 60 * 1000;
const _kShopListColumns =
    'id, name, address, rating, total_reviews, is_open, image_urls, latitude, longitude, target_gender, shop_phone, owner_id, city_id, promotion_tier, promotion_expires_at, offer_is_active, offer_name, offer_description, offer_coupon_code, offer_percentage, offer_min_amount, offer_valid_until, today_offer, description, opening_hours, facilities';

class _MemCacheEntry {
  final List<Map<String, dynamic>> data;
  final int timestampMs;
  const _MemCacheEntry(this.data, this.timestampMs);
}

class SalonRepository {
  SalonRepository._();
  static final SalonRepository instance = SalonRepository._();

  final _client = Supabase.instance.client;
  static final Map<String, _MemCacheEntry> _memCache = {};

  String _cacheKey(String? gender, int limit) =>
      '${_kCacheKeyPrefix}_${(gender ?? 'all').toLowerCase()}_$limit';

  String _cacheTsKey(String? gender, int limit) =>
      '${_cacheKey(gender, limit)}_ts';

  Future<List<Map<String, dynamic>>> fetchSalons({
    String? gender,
    String search = '',
    int limit = 20,
  }) async {
    final key = _cacheKey(gender, limit);
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    if (search.isEmpty) {
      final mem = _memCache[key];
      if (mem != null && nowMs - mem.timestampMs < _kCacheTtlMs) {
        return _sortSalonsByPromotion(mem.data);
      }

      if (await isCacheFresh(gender: gender, limit: limit)) {
        final cached = await _readCache(gender: gender, limit: limit);
        if (cached.isNotEmpty) {
          _memCache[key] = _MemCacheEntry(cached, nowMs);
          debugPrint('[SalonRepository] Returning cached salon list ($key).');
          return _sortSalonsByPromotion(cached);
        }
      }
    }

    try {
      final data =
          await _fetchFromNetwork(gender: gender, search: search, limit: limit);
      if (search.isEmpty) {
        _memCache[key] = _MemCacheEntry(data, nowMs);
        await _writeCache(data, gender: gender, limit: limit);
      }
      return _sortSalonsByPromotion(data);
    } catch (e) {
      debugPrint('[SalonRepository] Network error, falling back to cache: $e');
      final cached = await _readCache(gender: gender, limit: limit);
      return _sortSalonsByPromotion(cached);
    }
  }

  Future<List<Map<String, dynamic>>> searchSalons({
    String? gender,
    required String search,
  }) async {
    try {
      final data =
          await _fetchFromNetwork(gender: gender, search: search, limit: 50);
      return _sortSalonsByPromotion(data);
    } catch (e) {
      debugPrint('[SalonRepository] Search network error: $e');

      final cached = await _readCache(gender: gender, limit: 20);
      final sorted = _sortSalonsByPromotion(cached);
      if (search.isEmpty) return sorted;
      final q = search.toLowerCase();
      return sorted.where((s) {
        return (s['name'] ?? '').toString().toLowerCase().contains(q) ||
            (s['address'] ?? '').toString().toLowerCase().contains(q);
      }).toList();
    }
  }

  Future<Map<String, dynamic>?> fetchSalonById(dynamic salonId) async {
    try {
      return await _client
          .from('barber_shops')
          .select(_kShopListColumns)
          .eq('id', salonId)
          .maybeSingle();
    } catch (e) {
      debugPrint('[SalonRepository] fetchSalonById error: $e');
      return null;
    }
  }

  Future<bool> isCacheFresh({String? gender, int limit = 20}) async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getInt(_cacheTsKey(gender, limit)) ?? 0;
    return DateTime.now().millisecondsSinceEpoch - ts < _kCacheTtlMs;
  }

  Future<void> clearCache() async {
    _memCache.clear();
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where((k) => k.startsWith(_kCacheKeyPrefix) || k.startsWith('cached_salon_list'))
        .toList();
    for (final k in keys) {
      await prefs.remove(k);
    }
  }

  Future<List<Map<String, dynamic>>> _fetchFromNetwork({
    String? gender,
    String search = '',
    int limit = 20,
  }) async {
    var query = _client.from('barber_shops').select(_kShopListColumns);

    if (gender == 'Male') {
      query = query.or('target_gender.eq.Male,target_gender.eq.Unisex');
    } else if (gender == 'Female') {
      query = query.or('target_gender.eq.Female,target_gender.eq.Unisex');
    }

    if (search.trim().isNotEmpty) {
      final pattern = '%${search.trim()}%';
      query = query.or('name.ilike.$pattern,address.ilike.$pattern');
    }

    final response = await query.limit(limit);
    return List<Map<String, dynamic>>.from(response);
  }

  Future<void> _writeCache(
    List<Map<String, dynamic>> salons, {
    String? gender,
    int limit = 20,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey(gender, limit), jsonEncode(salons));
      await prefs.setInt(
          _cacheTsKey(gender, limit), DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('[SalonRepository] Cache write error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> _readCache({
    String? gender,
    int limit = 20,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cacheKey(gender, limit)) ??
          prefs.getString(_cacheKey(null, limit));
      if (raw == null) return [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('[SalonRepository] Cache read error: $e');
      return [];
    }
  }

  List<Map<String, dynamic>> _sortSalonsByPromotion(
      List<Map<String, dynamic>> salons) {
    final List<Map<String, dynamic>> list =
        List<Map<String, dynamic>>.from(salons);

    list.sort((a, b) {
      final tierA = _getEffectivePromotionTier(a);
      final tierB = _getEffectivePromotionTier(b);

      const weights = {
        'elite': 3,
        'premium': 2,
        'basic': 1,
        'none': 0,
      };

      final weightA = weights[tierA] ?? 0;
      final weightB = weights[tierB] ?? 0;

      final diff = weightB.compareTo(weightA);
      if (diff != 0) return diff;

      final ratingA = (a['rating'] as num?)?.toDouble() ?? 0.0;
      final ratingB = (b['rating'] as num?)?.toDouble() ?? 0.0;
      final ratingDiff = ratingB.compareTo(ratingA);
      if (ratingDiff != 0) return ratingDiff;

      final reviewsA = (a['total_reviews'] as num?)?.toInt() ?? 0;
      final reviewsB = (b['total_reviews'] as num?)?.toInt() ?? 0;
      return reviewsB.compareTo(reviewsA);
    });

    return list;
  }

  String _getEffectivePromotionTier(Map<String, dynamic> salon) {
    final tier = salon['promotion_tier']?.toString() ?? 'none';
    if (tier == 'none') return 'none';

    final expStr = salon['promotion_expires_at'];
    if (expStr == null) return 'none';

    try {
      final expiresAt = DateTime.parse(expStr.toString());
      if (expiresAt.isBefore(DateTime.now())) {
        return 'none';
      }
    } catch (_) {
      return 'none';
    }

    return tier;
  }
}
