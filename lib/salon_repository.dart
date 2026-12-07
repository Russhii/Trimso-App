import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _kCacheKey = 'cached_salon_list';
const _kCacheTtlMs = 15 * 60 * 1000;
const _kCacheTimestampKey = 'cached_salon_list_ts';

class SalonRepository {
  SalonRepository._();
  static final SalonRepository instance = SalonRepository._();

  final _client = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> fetchSalons({
    String? gender,
    String search = '',
    int limit = 20,
  }) async {
    // If the cache is fresh and we're not searching, return cached data to save bandwidth
    if (search.isEmpty && await isCacheFresh()) {
      final cached = await _readCache();
      if (cached.isNotEmpty) {
        debugPrint('[SalonRepository] Returning cached salon list (cache is fresh).');
        return _sortSalonsByPromotion(cached);
      }
    }

    try {
      final data =
          await _fetchFromNetwork(gender: gender, search: search, limit: limit);
      await _writeCache(data);
      return _sortSalonsByPromotion(data);
    } catch (e) {
      debugPrint('[SalonRepository] Network error, falling back to cache: $e');
      final cached = await _readCache();
      return _sortSalonsByPromotion(cached);
    }
  }

  Future<List<Map<String, dynamic>>> searchSalons({
    String? gender,
    required String search,
  }) async {
    try {
      final data = await _fetchFromNetwork(gender: gender, search: search, limit: 50);
      return _sortSalonsByPromotion(data);
    } catch (e) {
      debugPrint('[SalonRepository] Search network error: $e');

      final cached = await _readCache();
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
          .select('*, reviews(rating)')
          .eq('id', salonId)
          .maybeSingle();
    } catch (e) {
      debugPrint('[SalonRepository] fetchSalonById error: $e');
      return null;
    }
  }

  Future<bool> isCacheFresh() async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getInt(_kCacheTimestampKey) ?? 0;
    return DateTime.now().millisecondsSinceEpoch - ts < _kCacheTtlMs;
  }

  Future<void> clearCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kCacheKey);
    await prefs.remove(_kCacheTimestampKey);
  }

  Future<List<Map<String, dynamic>>> _fetchFromNetwork({
    String? gender,
    String search = '',
    int limit = 20,
  }) async {
    var query = _client.from('barber_shops').select('*, reviews(rating)');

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

  Future<void> _writeCache(List<Map<String, dynamic>> salons) async {
    try {
      final prefs = await SharedPreferences.getInstance();

      final slim = salons
          .map((s) => {
                'id': s['id'],
                'name': s['name'],
                'address': s['address'],
                'rating': s['rating'],
                'is_open': s['is_open'],
                'image_urls': s['image_urls'],
                'latitude': s['latitude'],
                'longitude': s['longitude'],
                'target_gender': s['target_gender'],
                'reviews': s['reviews'],
                'shop_phone': s['shop_phone'],
                'owner_id': s['owner_id'],
                'total_reviews': s['total_reviews'],
                'promotion_tier': s['promotion_tier'],
                'promotion_expires_at': s['promotion_expires_at'],
              })
          .toList();
      await prefs.setString(_kCacheKey, jsonEncode(slim));
      await prefs.setInt(
          _kCacheTimestampKey, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('[SalonRepository] Cache write error: $e');
    }
  }

  Future<List<Map<String, dynamic>>> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCacheKey);
      if (raw == null) return [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('[SalonRepository] Cache read error: $e');
      return [];
    }
  }

  List<Map<String, dynamic>> _sortSalonsByPromotion(List<Map<String, dynamic>> salons) {
    final List<Map<String, dynamic>> list = List<Map<String, dynamic>>.from(salons);
    
    list.sort((a, b) {
      // 1. Resolve promotion status with auto-expiration check
      final tierA = _getEffectivePromotionTier(a);
      final tierB = _getEffectivePromotionTier(b);

      final weights = {
        'elite': 3,
        'premium': 2,
        'basic': 1,
        'none': 0,
      };

      final weightA = weights[tierA] ?? 0;
      final weightB = weights[tierB] ?? 0;

      final diff = weightB.compareTo(weightA);
      if (diff != 0) return diff;

      // 2. Secondary fallback: rating (highest first)
      final ratingA = (a['rating'] as num?)?.toDouble() ?? 0.0;
      final ratingB = (b['rating'] as num?)?.toDouble() ?? 0.0;
      final ratingDiff = ratingB.compareTo(ratingA);
      if (ratingDiff != 0) return ratingDiff;

      // 3. Tertiary fallback: total reviews (highest first)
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
