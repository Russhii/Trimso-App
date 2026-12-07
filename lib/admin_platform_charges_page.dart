import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'platform_charge_service.dart';

class AdminPlatformChargesPage extends StatefulWidget {
  const AdminPlatformChargesPage({super.key});

  @override
  State<AdminPlatformChargesPage> createState() =>
      _AdminPlatformChargesPageState();
}

class _AdminPlatformChargesPageState extends State<AdminPlatformChargesPage> {
  final Color primaryTeal = const Color(0xFF147D73);
  final Color textDark = const Color(0xFF1E293B);
  final Color textGray = const Color(0xFF64748B);

  bool _isLoading = true;
  double _defaultCharge = PlatformChargeService.fallbackDefaultCharge;
  List<CityPlatformChargeRecord> _cityCharges = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        PlatformChargeService.instance.fetchDefaultBookingCharge(),
        PlatformChargeService.instance.fetchCityPlatformCharges(),
      ]);
      if (mounted) {
        setState(() {
          _defaultCharge = results[0] as double;
          _cityCharges = results[1] as List<CityPlatformChargeRecord>;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to load platform charges: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _showEditDefaultChargeDialog() async {
    final ctrl = TextEditingController(text: _defaultCharge.toStringAsFixed(0));
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Edit Default Platform Charge',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Default Charge (₹)',
              prefixText: '₹ ',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            validator: (val) {
              final parsed = double.tryParse((val ?? '').trim());
              if (parsed == null || parsed < 0) {
                return 'Enter a valid amount (≥ 0)';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryTeal,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final newCharge = double.parse(ctrl.text.trim());
      try {
        await PlatformChargeService.instance.updateDefaultBookingCharge(newCharge);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Default platform charge updated'),
              backgroundColor: Colors.green,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Future<void> _showCityChargeDialog({CityPlatformChargeRecord? existing}) async {
    final cityCtrl = TextEditingController(text: existing?.cityName ?? '');
    final stateCtrl = TextEditingController(text: existing?.state ?? '');
    final chargeCtrl = TextEditingController(
      text: (existing?.bookingCharge ?? _defaultCharge).toStringAsFixed(0),
    );
    bool isActive = existing?.isActive ?? true;
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            existing == null ? 'Add City Platform Charge' : 'Edit ${existing.cityName}',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 17),
          ),
          content: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: cityCtrl,
                    enabled: existing == null,
                    decoration: InputDecoration(
                      labelText: 'City Name',
                      hintText: 'e.g. Mumbai',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (val) =>
                        (val == null || val.trim().isEmpty) ? 'City is required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: stateCtrl,
                    enabled: existing == null,
                    decoration: InputDecoration(
                      labelText: 'State (Optional)',
                      hintText: 'e.g. Maharashtra',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: chargeCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Platform Booking Charge (₹)',
                      prefixText: '₹ ',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    validator: (val) {
                      final parsed = double.tryParse((val ?? '').trim());
                      if (parsed == null || parsed < 0) {
                        return 'Enter a valid amount (≥ 0)';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Active',
                      style: GoogleFonts.poppins(fontSize: 14),
                    ),
                    activeThumbColor: primaryTeal,
                    value: isActive,
                    onChanged: (v) => setDialogState(() => isActive = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryTeal,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Save', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true) {
      try {
        await PlatformChargeService.instance.upsertCityPlatformCharge(
          cityName: cityCtrl.text.trim(),
          state: stateCtrl.text.trim(),
          bookingCharge: double.parse(chargeCtrl.text.trim()),
          isActive: isActive,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                existing == null
                    ? 'City platform charge added'
                    : 'City platform charge updated',
              ),
              backgroundColor: Colors.green,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Future<void> _toggleCityStatus(CityPlatformChargeRecord record) async {
    try {
      await PlatformChargeService.instance.toggleCityPlatformCharge(
        configId: record.id,
        isActive: !record.isActive,
      );
      _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _deleteCityCharge(CityPlatformChargeRecord record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Remove ${record.cityName} Charge?',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Salons in ${record.cityName} will automatically fall back to the default platform charge (₹${_defaultCharge.toStringAsFixed(0)}).',
          style: GoogleFonts.poppins(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await PlatformChargeService.instance.deleteCityPlatformCharge(record.id);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${record.cityName} removed; now using default charge'),
              backgroundColor: Colors.green,
            ),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1A1A1A),
        foregroundColor: Colors.white,
        title: Text(
          'Platform Charges',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCityChargeDialog(),
        backgroundColor: primaryTeal,
        icon: const Icon(Icons.add_location_alt_rounded, color: Colors.white),
        label: Text(
          'Add City',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryTeal))
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.05),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: primaryTeal.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            Icons.account_balance_wallet_rounded,
                            color: primaryTeal,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Default Platform Charge',
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  color: textGray,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '₹${_defaultCharge.toStringAsFixed(0)} per booking',
                                style: GoogleFonts.poppins(
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  color: textDark,
                                ),
                              ),
                              Text(
                                'Used when a salon city has no active city override',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: textGray,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ElevatedButton.icon(
                          onPressed: _showEditDefaultChargeDialog,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryTeal,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text('Edit'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'City-Wise Platform Charges',
                    style: GoogleFonts.poppins(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: textDark,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_cityCharges.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Center(
                        child: Text(
                          'No city-specific charges configured.\nAll cities currently use the default ₹${_defaultCharge.toStringAsFixed(0)}.',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(color: textGray, fontSize: 13),
                        ),
                      ),
                    )
                  else
                    ..._cityCharges.map((record) => Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: record.isActive
                                  ? primaryTeal.withValues(alpha: 0.25)
                                  : Colors.grey.shade300,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          record.cityName,
                                          style: GoogleFonts.poppins(
                                            fontSize: 16,
                                            fontWeight: FontWeight.bold,
                                            color: textDark,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: record.isActive
                                                ? Colors.green.withValues(alpha: 0.1)
                                                : Colors.grey.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(20),
                                          ),
                                          child: Text(
                                            record.isActive ? 'Active' : 'Inactive',
                                            style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: record.isActive
                                                  ? Colors.green.shade700
                                                  : textGray,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (record.state != null &&
                                        record.state!.isNotEmpty)
                                      Text(
                                        record.state!,
                                        style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          color: textGray,
                                        ),
                                      ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Platform Charge: ₹${record.bookingCharge.toStringAsFixed(0)}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: primaryTeal,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Switch(
                                activeThumbColor: primaryTeal,
                                value: record.isActive,
                                onChanged: (_) => _toggleCityStatus(record),
                              ),
                              IconButton(
                                icon: Icon(Icons.edit_outlined, color: primaryTeal),
                                tooltip: 'Edit',
                                onPressed: () =>
                                    _showCityChargeDialog(existing: record),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.redAccent),
                                tooltip: 'Delete',
                                onPressed: () => _deleteCityCharge(record),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
    );
  }
}
