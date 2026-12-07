import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'subscription_manager.dart';
import 'salon_repository.dart';

class PromotionPage extends StatefulWidget {
  final int salonId;
  final String salonName;

  const PromotionPage({
    super.key,
    required this.salonId,
    required this.salonName,
  });

  @override
  State<PromotionPage> createState() => _PromotionPageState();
}

class _PromotionPageState extends State<PromotionPage> with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  bool _isPurchasing = false;
  String _activeTier = 'none';
  DateTime? _expiresAt;
  List<Map<String, dynamic>> _history = [];
  
  List<dynamic> _products = [];
  late AnimationController _celebrationController;
  bool _showCelebration = false;
  String _justPurchasedTier = 'basic';

  final Color primaryTeal = const Color(0xFF147D73);
  final Color accentOrange = const Color(0xFFF59E0B);
  final Color accentGold = const Color(0xFFD97706);
  final Color bgLight = const Color(0xFFF8FAFC);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  @override
  void initState() {
    super.initState();
    _celebrationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    );
    
    SubscriptionManager.instance.onPurchaseSuccess = (tier) {
      // Invalidate local salon list cache to show premium badges immediately on dashboard
      SalonRepository.instance.clearCache();
      if (mounted) {
        setState(() {
          _isPurchasing = false;
          _justPurchasedTier = tier;
          _showCelebration = true;
        });
        _celebrationController.forward(from: 0.0);
        _loadSubscriptionData();
      }
    };

    SubscriptionManager.instance.onPurchaseFailed = (err) {
      if (mounted) {
        setState(() => _isPurchasing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Subscription failed: $err"),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    };

    _loadSubscriptionData();
  }

  @override
  void dispose() {
    _celebrationController.dispose();
    super.dispose();
  }

  Future<void> _loadSubscriptionData() async {
    setState(() => _isLoading = true);
    
    // 1. Always load products first, completely independently
    try {
      _products = await SubscriptionManager.instance.loadProducts();
    } catch (e) {
      debugPrint("❌ Error loading product tiers: $e");
    }

    // 2. Load active tier from barber_shops
    try {
      final shopRes = await _supabase
          .from('barber_shops')
          .select('promotion_tier, promotion_expires_at')
          .eq('id', widget.salonId)
          .maybeSingle();

      if (shopRes != null) {
        _activeTier = shopRes['promotion_tier']?.toString() ?? 'none';
        final expStr = shopRes['promotion_expires_at'];
        _expiresAt = expStr != null ? DateTime.parse(expStr.toString()).toLocal() : null;
        
        // Auto-expire check client-side (for visual accuracy)
        if (_expiresAt != null && _expiresAt!.isBefore(DateTime.now())) {
          _activeTier = 'none';
        }
      }
    } catch (e) {
      debugPrint("❌ Error loading active promotion tier from database: $e");
    }

    // 3. Fetch history logs from owner_subscriptions
    try {
      final histRes = await _supabase
          .from('owner_subscriptions')
          .select('*')
          .eq('salon_id', widget.salonId)
          .order('created_at', ascending: false);

      _history = List<Map<String, dynamic>>.from(histRes);
    } catch (e) {
      debugPrint("❌ Error loading owner subscription history from database: $e");
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  void _initiateSubscribe(dynamic product) {
    if (!SubscriptionManager.instance.useMock) {
      setState(() => _isPurchasing = true);
      SubscriptionManager.instance.subscribe(product, widget.salonId,
          onComplete: (success) {
        if (!success && mounted) {
          setState(() => _isPurchasing = false);
        }
      });
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return _buildSimulatedPurchaseSheet(product);
      },
    );
  }

  Widget _buildSimulatedPurchaseSheet(dynamic product) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.center,
            child: Container(
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.security_rounded, color: primaryTeal, size: 24),
              const SizedBox(width: 8),
              Text(
                "Simulated App Store Checkout",
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: textDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: bgLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade100),
            ),
            child: Column(
              children: [
                Text(
                  product.title,
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: textDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  product.description,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: textGray,
                  ),
                ),
                const Divider(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("Billing Frequency", style: GoogleFonts.poppins(color: textGray, fontSize: 13)),
                    Text("Monthly (Auto-Renew)", style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13, color: textDark)),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text("Total Price", style: GoogleFonts.poppins(color: textGray, fontSize: 13)),
                    Text(product.price, style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18, color: primaryTeal)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            "Developer Sandbox Notice: Tapping 'Confirm Simulated Payment' will generate a mock cryptographically secure receipt token and dispatch it to your backend Supabase Edge Function to securely authorize this promotion tier without charge.",
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 10,
              color: textGray,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryTeal,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
            ),
            onPressed: () {
              Navigator.pop(context);
              setState(() => _isPurchasing = true);
              SubscriptionManager.instance.subscribe(product, widget.salonId, onComplete: (success) {
                if (!success && mounted) {
                  setState(() => _isPurchasing = false);
                }
              });
            },
            child: Text(
              "Confirm Simulated Payment",
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                color: Colors.white,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: bgLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textDark),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          "Promote ${widget.salonName}",
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.bold,
            color: textDark,
            fontSize: 18,
          ),
        ),
        centerTitle: true,
      ),
      body: Stack(
        children: [
          _isLoading
              ? Center(child: SpinKitDoubleBounce(color: primaryTeal, size: 50))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildActiveSubscriptionHeader(),
                      const SizedBox(height: 28),
                      Text(
                        "Boost Your Visibility",
                        style: GoogleFonts.poppins(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: textDark,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        "Attract up to 3x more customers by subscribing to monthly promotional spotlight plans.",
                        style: GoogleFonts.poppins(fontSize: 13, color: textGray),
                      ),
                      const SizedBox(height: 20),
                      ..._products.map((p) => _buildProductCard(p)),
                      const SizedBox(height: 32),
                      _buildFeatureMatrix(),
                      const SizedBox(height: 32),
                      _buildHistoryLogs(),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
          if (_isPurchasing)
            Container(
              color: Colors.black.withValues(alpha: 0.4),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SpinKitFadingCube(color: primaryTeal, size: 50.0),
                    const SizedBox(height: 24),
                    Text(
                      "Validating receipt securely...",
                      style: GoogleFonts.poppins(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_showCelebration) _buildCelebrationOverlay(),
        ],
      ),
    );
  }

  Widget _buildActiveSubscriptionHeader() {
    if (_activeTier == 'none') {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.grey.shade100),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 10,
              offset: const Offset(0, 4),
            )
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: textGray.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.rocket_launch_rounded, color: textGray, size: 24),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "No Active Promotion",
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: textDark,
                    ),
                  ),
                  Text(
                    "Your salon is currently placed normally in search queries.",
                    style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final Color badgeColor = _activeTier == 'elite'
        ? accentGold
        : _activeTier == 'premium'
            ? accentOrange
            : primaryTeal;

    final String tierName = _activeTier == 'elite'
        ? "Elite Spotlight"
        : _activeTier == 'premium'
            ? "Premium Spotlight"
            : "Promoted Basic";

    final String expiryText = _expiresAt != null
        ? "Active until ${DateFormat('MMMM d, yyyy').format(_expiresAt!)}"
        : "Active Subscription";

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [badgeColor.withValues(alpha: 0.08), badgeColor.withValues(alpha: 0.15)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: badgeColor.withValues(alpha: 0.3), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: badgeColor.withValues(alpha: 0.1),
            blurRadius: 16,
            offset: const Offset(0, 6),
          )
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: badgeColor,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.stars_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      tierName,
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: textDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        "LIVE",
                        style: GoogleFonts.poppins(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  expiryText,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: textDark.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductCard(dynamic product) {
    final String productId = product.id;
    final String tier = productId.contains('basic')
        ? 'basic'
        : productId.contains('premium')
            ? 'premium'
            : 'elite';

    final bool isActive = _activeTier == tier;

    final Color themeColor = tier == 'elite'
        ? accentGold
        : tier == 'premium'
            ? accentOrange
            : primaryTeal;

    final Widget tierBadge = tier == 'elite'
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.workspace_premium_rounded, color: themeColor, size: 16),
              const SizedBox(width: 4),
              Text("ELITE", style: GoogleFonts.poppins(color: themeColor, fontWeight: FontWeight.bold, fontSize: 11)),
            ],
          )
        : tier == 'premium'
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.bolt_rounded, color: themeColor, size: 16),
                  const SizedBox(width: 4),
                  Text("SPOTLIGHT", style: GoogleFonts.poppins(color: themeColor, fontWeight: FontWeight.bold, fontSize: 11)),
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.verified_rounded, color: themeColor, size: 16),
                  const SizedBox(width: 4),
                  Text("BASIC", style: GoogleFonts.poppins(color: themeColor, fontWeight: FontWeight.bold, fontSize: 11)),
                ],
              );

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isActive ? themeColor : Colors.grey.shade100,
          width: isActive ? 2 : 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: isActive 
                ? themeColor.withValues(alpha: 0.08) 
                : Colors.black.withValues(alpha: 0.02),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                tierBadge,
                Text(
                  product.price,
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: themeColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              product.title,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.bold,
                fontSize: 17,
                color: textDark,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              product.description,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: textGray,
                height: 1.4,
              ),
            ),
            const Divider(height: 28),
            Row(
              children: [
                Expanded(
                  child: Text(
                    isActive ? "Current Active Promotion" : "Unlock marketing tier",
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? themeColor : textGray,
                    ),
                  ),
                ),
                SizedBox(
                  height: 38,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isActive ? Colors.grey.shade100 : themeColor,
                      foregroundColor: isActive ? themeColor : Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onPressed: isActive ? null : () => _initiateSubscribe(product),
                    child: Text(
                      isActive ? "Active" : "Subscribe",
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFeatureMatrix() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "Tiers Feature Matrix",
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: textDark,
            ),
          ),
          const SizedBox(height: 16),
          _buildMatrixRow("Search Weighting Boost", "1.2x Boost", "1.5x Boost", "2.0x (Top spot)"),
          const Divider(height: 20),
          _buildMatrixRow("Client Card Badge", "Teal Featured", "Orange Spotlight", "Gold Partner Crown"),
          const Divider(height: 20),
          _buildMatrixRow("Home list Pinning", "Nearby section", "Top Rated horizontal", "Map Card Showcase"),
          const Divider(height: 20),
          _buildMatrixRow("Premium Borders", "None", "Sparkling Orange", "Gold-glowing animated"),
        ],
      ),
    );
  }

  Widget _buildMatrixRow(String title, String basic, String premium, String elite) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13, color: textDark)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildMatrixCell("Basic", basic, primaryTeal),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildMatrixCell("Spotlight", premium, accentOrange),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildMatrixCell("Elite", elite, accentGold),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMatrixCell(String header, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            header,
            style: GoogleFonts.poppins(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: textDark,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryLogs() {
    if (_history.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "Transaction Logs",
          style: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: textDark,
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.grey.shade100),
          ),
          child: ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _history.length > 5 ? 5 : _history.length,
            separatorBuilder: (ctx, i) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final log = _history[index];
              final date = DateTime.parse(log['created_at']).toLocal();
              final String tier = log['tier']?.toString() ?? 'basic';
              
              final String tierName = tier == 'elite'
                  ? "Elite Subscription"
                  : tier == 'premium'
                      ? "Premium Spotlight"
                      : "Promoted Basic";

              final Color color = tier == 'elite'
                  ? accentGold
                  : tier == 'premium'
                      ? accentOrange
                      : primaryTeal;

              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                title: Text(
                  tierName,
                  style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13, color: textDark),
                ),
                subtitle: Text(
                  "Processed via ${log['purchase_source'].toString().toUpperCase()} • ${DateFormat('MMM d, yyyy • h:mm a').format(date)}",
                  style: GoogleFonts.poppins(fontSize: 11, color: textGray),
                ),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    log['status'].toString().toUpperCase(),
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.bold,
                      fontSize: 10,
                      color: color,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCelebrationOverlay() {
    return AnimatedBuilder(
      animation: _celebrationController,
      builder: (context, child) {
        final val = _celebrationController.value;
        final double opacity = val < 0.2 
            ? (val / 0.2) 
            : val > 0.8 
                ? ((1.0 - val) / 0.2)
                : 1.0;

        final Color color = _justPurchasedTier == 'elite'
            ? accentGold
            : _justPurchasedTier == 'premium'
                ? accentOrange
                : primaryTeal;

        return Positioned.fill(
          child: IgnorePointer(
            ignoring: val > 0.9,
            child: Container(
              color: Colors.black.withValues(alpha: 0.8 * opacity),
              child: Center(
                child: Opacity(
                  opacity: opacity,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ScaleTransition(
                        scale: CurvedAnimation(
                          parent: _celebrationController,
                          curve: const Interval(0.0, 0.5, curve: Curves.elasticOut),
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(28),
                          decoration: BoxDecoration(
                            color: color,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: color.withValues(alpha: 0.4),
                                blurRadius: 32,
                                spreadRadius: 10,
                              )
                            ],
                          ),
                          child: Icon(
                            _justPurchasedTier == 'elite' 
                                ? Icons.workspace_premium_rounded 
                                : Icons.rocket_launch_rounded,
                            color: Colors.white,
                            size: 72,
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      ScaleTransition(
                        scale: CurvedAnimation(
                          parent: _celebrationController,
                          curve: const Interval(0.2, 0.7, curve: Curves.easeOut),
                        ),
                        child: Column(
                          children: [
                            Text(
                              "PROMOTION ACTIVE!",
                              style: GoogleFonts.poppins(
                                color: color,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 2,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 40),
                              child: Text(
                                _justPurchasedTier == 'elite'
                                    ? "Your salon is now showcase active on the home screen map and has 2.0x search ranking priority!"
                                    : _justPurchasedTier == 'premium'
                                        ? "Your salon has a sparkling orange border and 1.5x search ranking boost!"
                                        : "Your salon is now pinned to 'Nearby Shops' with a teal Featured badge!",
                                textAlign: TextAlign.center,
                                style: GoogleFonts.poppins(
                                  color: Colors.white,
                                  fontSize: 14,
                                  height: 1.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 48),
                      if (val > 0.85)
                        const SizedBox.shrink()
                      else
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: textDark,
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
                          ),
                          onPressed: () {
                            setState(() => _showCelebration = false);
                          },
                          child: Text(
                            "Let's go!",
                            style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        )
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
