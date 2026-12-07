import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'map_page.dart';
import 'owner_home_page.dart';
import 'platform_charge_service.dart';

class BarberShopDetailsPage extends StatefulWidget {
  final int? shopId;

  const BarberShopDetailsPage({super.key, this.shopId});

  @override
  State<BarberShopDetailsPage> createState() => _BarberShopDetailsPageState();
}

class _BarberShopDetailsPageState extends State<BarberShopDetailsPage> {
  final _formKey = GlobalKey<FormState>();

  static const Color primaryTeal = Color(0xFF147D73);
  static const Color textDark = Color(0xFF1E293B);
  static const Color textGray = Color(0xFF64748B);

  final _shopNameCtrl = TextEditingController();
  final _shopPhoneCtrl = TextEditingController();
  final _descriptionCtrl = TextEditingController();
  final _facilitiesCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  final _buildingCtrl = TextEditingController();
  final _floorCtrl = TextEditingController();

  double? _latitude;
  double? _longitude;
  int? _cityId;
  String? _cityName;
  String? _stateName;
  String? _countryName;
  bool _isSaving = false;
  bool _isLoadingData = true;

  List<ShopImageWrapper> _galleryItems = [];
  final ImagePicker _picker = ImagePicker();

  String? _selectedGenderType;
  final List<String> _genderOptions = ['Male', 'Female', 'Unisex'];
  TimeOfDay _openingTime = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _closingTime = const TimeOfDay(hour: 21, minute: 0);
  List<Map<String, TextEditingController>> _services = [];
  List<Map<String, TextEditingController>> _staff = [];

  @override
  void initState() {
    super.initState();
    if (widget.shopId != null) {
      _loadExistingData();
    } else {
      _addService();
      _addStaff();
      _isLoadingData = false;
    }
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _shopPhoneCtrl.dispose();
    _descriptionCtrl.dispose();
    _facilitiesCtrl.dispose();
    _locationCtrl.dispose();
    _buildingCtrl.dispose();
    _floorCtrl.dispose();
    for (final s in _services) {
      for (final c in s.values) {
        c.dispose();
      }
    }
    for (final m in _staff) {
      for (final c in m.values) {
        c.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _loadExistingData() async {
    try {
      final shopData = await Supabase.instance.client
          .from('barber_shops')
          .select('*, cities(name, state, country)')
          .eq('id', widget.shopId!)
          .single();

      final servicesData = await Supabase.instance.client
          .from('services')
          .select()
          .eq('salon_id', widget.shopId!);

      final staffData = await Supabase.instance.client
          .from('staff')
          .select()
          .eq('salon_id', widget.shopId!);

      if (mounted) {
        setState(() {
          _shopNameCtrl.text = shopData['name'] ?? '';
          _shopPhoneCtrl.text = shopData['shop_phone'] ?? '';
          _descriptionCtrl.text = shopData['description'] ?? '';
          _facilitiesCtrl.text = shopData['facilities'] ?? '';
          _locationCtrl.text = shopData['address'] ?? '';
          _buildingCtrl.text = shopData['building_name'] ?? '';
          _floorCtrl.text = shopData['floor_no'] ?? '';
          _latitude = shopData['latitude'];
          _longitude = shopData['longitude'];
          _cityId = (shopData['city_id'] as num?)?.toInt();
          final cityObj = shopData['cities'] as Map<String, dynamic>?;
          _cityName = cityObj?['name']?.toString() ??
              PlatformChargeService.extractCityFromAddress(
                shopData['address']?.toString() ?? '',
              );
          _stateName = cityObj?['state']?.toString();
          _countryName = cityObj?['country']?.toString() ?? 'India';
          _selectedGenderType = shopData['target_gender'];

          if (shopData['image_urls'] != null) {
            final List<dynamic> urls = shopData['image_urls'];
            _galleryItems = urls
                .map((url) => ShopImageWrapper(url: url.toString()))
                .toList();
          }

          if (shopData['opening_hours'] != null) {
            final String hoursStr = shopData['opening_hours'].toString();
            final parts = hoursStr.split(' - ');
            if (parts.length == 2) {
              _openingTime = _parseTimeString(parts[0]);
              _closingTime = _parseTimeString(parts[1]);
            }
          }

          _services = (servicesData as List)
              .map((s) => {
                    'name': TextEditingController(text: s['name']),
                    'price': TextEditingController(text: s['price'].toString()),
                    'duration': TextEditingController(
                        text: (s['duration_minutes'] ?? 30).toString()),
                  })
              .toList();

          _staff = (staffData as List)
              .map((s) => {
                    'name': TextEditingController(text: s['name']),
                    'phone': TextEditingController(text: s['phone'] ?? ''),
                    'specialty':
                        TextEditingController(text: s['specialty'] ?? ''),
                  })
              .toList();

          _isLoadingData = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingData = false);
    }
  }

  Future<void> _pickImages() async {
    final List<XFile> images = await _picker.pickMultiImage(
      imageQuality: 60,
      maxWidth: 1080,
      maxHeight: 1080,
    );

    if (images.isNotEmpty) {
      setState(() {
        for (var xFile in images) {
          _galleryItems.add(ShopImageWrapper(file: File(xFile.path)));
        }
      });
    }
  }

  void _setAsMainImage(int index) {
    setState(() {
      final item = _galleryItems.removeAt(index);
      _galleryItems.insert(0, item);
    });
  }

  void _removeImage(int index) {
    setState(() => _galleryItems.removeAt(index));
  }

  Future<void> _saveShopDetails() async {
    if (!_formKey.currentState!.validate()) return;
    if (_galleryItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Please select at least one image")));
      return;
    }

    setState(() => _isSaving = true);
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      List<String> finalImageUrls = [];
      final storage = Supabase.instance.client.storage.from('avatars');

      int i = 0;
      for (var item in _galleryItems) {
        if (item.isNetwork) {
          finalImageUrls.add(item.url!);
        } else if (item.isFile) {
          i++;
          final fileExt = item.file!.path.split('.').last;
          final fileName =
              'shops/$userId/${DateTime.now().millisecondsSinceEpoch}_$i.$fileExt';

          await storage.upload(fileName, item.file!);
          final imageUrl = storage.getPublicUrl(fileName);
          finalImageUrls.add(imageUrl);
        }
      }

      final openingHours =
          '${_formatTimeOfDay(_openingTime)} - ${_formatTimeOfDay(_closingTime)}';

      final String? resolvedCityInput = (_cityName != null && _cityName!.trim().isNotEmpty)
          ? _cityName!.trim()
          : PlatformChargeService.extractCityFromAddress(_locationCtrl.text.trim());

      int? resolvedCityId = _cityId;
      if (resolvedCityInput != null && resolvedCityInput.isNotEmpty) {
        resolvedCityId = await PlatformChargeService.instance.resolveOrCreateCityId(
          cityName: resolvedCityInput,
          state: _stateName,
          country: _countryName ?? 'India',
        ) ?? _cityId;
      }

      final Map<String, dynamic> shopData = {
        'owner_id': userId,
        'name': _shopNameCtrl.text.trim(),
        'shop_phone': _shopPhoneCtrl.text.trim(),
        'address': _locationCtrl.text.trim(),
        if (resolvedCityId != null) 'city_id': resolvedCityId,
        'building_name': _buildingCtrl.text.trim(),
        'floor_no': _floorCtrl.text.trim(),
        'latitude': _latitude,
        'longitude': _longitude,
        'description': _descriptionCtrl.text.trim(),
        'opening_hours': openingHours,
        'facilities': _facilitiesCtrl.text.trim(),
        'image_urls': finalImageUrls,
        'target_gender': _selectedGenderType,
      };

      int salonId;
      if (widget.shopId == null) {
        shopData['is_open'] = true;
        shopData['rating'] = 0.0;
        final res = await Supabase.instance.client
            .from('barber_shops')
            .insert(shopData)
            .select()
            .single();
        salonId = res['id'];
      } else {
        await Supabase.instance.client
            .from('barber_shops')
            .update(shopData)
            .eq('id', widget.shopId!);
        salonId = widget.shopId!;
        await Supabase.instance.client
            .from('services')
            .delete()
            .eq('salon_id', salonId);
        await Supabase.instance.client
            .from('staff')
            .delete()
            .eq('salon_id', salonId);
      }

      for (var service in _services) {
        if (service['name']!.text.isNotEmpty) {
          await Supabase.instance.client.from('services').insert({
            'salon_id': salonId,
            'name': service['name']!.text.trim(),
            'price': double.tryParse(service['price']!.text.trim()) ?? 0.0,
            'duration_minutes':
                int.tryParse(service['duration']?.text.trim() ?? '30') ?? 30,
          });
        }
      }
      for (var member in _staff) {
        if (member['name']!.text.isNotEmpty) {
          await Supabase.instance.client.from('staff').insert({
            'salon_id': salonId,
            'name': member['name']!.text.trim(),
            'phone': member['phone']!.text.trim(),
            'specialty': member['specialty']!.text.trim(),
          });
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("Shop Saved!"), backgroundColor: Colors.green));
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        } else {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const OwnerHomePage()),
          );
        }
      }
      return;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text("Error: $e")));
        setState(() => _isSaving = false);
      }
    }
  }

  TimeOfDay _parseTimeString(String timeStr) {
    try {
      final parts = timeStr.trim().split(' ');
      if (parts.length != 2) return const TimeOfDay(hour: 9, minute: 0);
      final timeParts = parts[0].split(':');
      int hour = int.parse(timeParts[0]);
      int minute = int.parse(timeParts[1]);
      bool isPM = parts[1].toUpperCase() == 'PM';
      if (isPM && hour < 12) hour += 12;
      if (!isPM && hour == 12) hour = 0;
      return TimeOfDay(hour: hour, minute: minute);
    } catch (_) {
      return const TimeOfDay(hour: 9, minute: 0);
    }
  }

  String _formatTimeOfDay(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final per = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$min $per';
  }

  void _addService() {
    setState(() => _services.add({
          'name': TextEditingController(),
          'price': TextEditingController(),
          'duration': TextEditingController(text: '30')
        }));
  }

  void _removeService(int index) {
    final removed = _services.removeAt(index);
    for (final c in removed.values) {
      c.dispose();
    }
    setState(() {});
  }

  void _addStaff() {
    setState(() => _staff.add({
          'name': TextEditingController(),
          'phone': TextEditingController(),
          'specialty': TextEditingController()
        }));
  }

  void _removeStaff(int index) {
    final removed = _staff.removeAt(index);
    for (final c in removed.values) {
      c.dispose();
    }
    setState(() {});
  }


  Future<void> _openMap() async {
    final result = await Navigator.push(context,
        MaterialPageRoute(builder: (context) => const MapPickerPage()));
    if (result != null && result is Map<String, dynamic>) {
      final pickedAddress = result['address']?.toString() ?? '';
      final rawCity = result['city']?.toString();
      final extractedCity = (rawCity != null && rawCity.trim().isNotEmpty)
          ? PlatformChargeService.formatCityDisplayName(rawCity)
          : PlatformChargeService.extractCityFromAddress(pickedAddress);

      setState(() {
        _locationCtrl.text = pickedAddress;
        _latitude = result['lat'];
        _longitude = result['lng'];
        _cityName = extractedCity;
        _stateName = result['state']?.toString();
        _countryName = result['country']?.toString() ?? 'India';
        _cityId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingData) {
      return const Scaffold(
          body: Center(
              child: SpinKitPulsingGrid(color: primaryTeal, size: 50.0)));
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
          title: Text("Shop Details",
              style: GoogleFonts.poppins(
                  color: textDark, fontWeight: FontWeight.bold)),
          backgroundColor: Colors.white,
          elevation: 0,
          leading: const BackButton(color: textDark)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTextField("Shop Name", _shopNameCtrl),
              const SizedBox(height: 16),
              _buildTextField("Phone Number", _shopPhoneCtrl, isPhone: true),
              const SizedBox(height: 16),
              _buildSectionTitle("Salon Type"),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedGenderType,
                decoration: _inputDecoration("Select Type"),
                items: _genderOptions
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
                onChanged: (val) => setState(() => _selectedGenderType = val),
                validator: (val) => val == null ? 'Required' : null,
              ),
              const SizedBox(height: 16),
              _buildTextField("Description", _descriptionCtrl,
                  isMultiline: true),
              const SizedBox(height: 16),
              _buildTextField(
                "Facilities (e.g. Wi-Fi, AC, Parking - Optional)",
                _facilitiesCtrl,
                isRequired: false,
              ),
              const SizedBox(height: 24),
              _buildSectionTitle("Location Details"),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: _openMap,
                child: AbsorbPointer(
                  child: TextFormField(
                    controller: _locationCtrl,
                    validator: (val) => val!.isEmpty ? "Required" : null,
                    decoration: _inputDecoration("Shop Address (Tap to Pick)")
                        .copyWith(
                            suffixIcon:
                                const Icon(Icons.map, color: primaryTeal)),
                  ),
                ),
              ),
              if (_cityName != null && _cityName!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: primaryTeal.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: primaryTeal.withValues(alpha: 0.25)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_city_rounded, size: 18, color: primaryTeal),
                      const SizedBox(width: 8),
                      Text(
                        'Detected City: $_cityName',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                    child: _buildTextField("Building (Optional)", _buildingCtrl,
                        isRequired: false)),
                const SizedBox(width: 16),
                Expanded(
                    child: _buildTextField("Floor (Optional)", _floorCtrl,
                        isRequired: false))
              ]),
              const SizedBox(height: 24),
              _buildSectionTitle("Opening Hours"),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                    child: InkWell(
                        onTap: () async {
                          final t = await showTimePicker(
                              context: context, initialTime: _openingTime);
                          if (t != null) setState(() => _openingTime = t);
                        },
                        child: _buildTimeBox("Open", _openingTime))),
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text("—",
                        style: TextStyle(fontSize: 24, color: textGray))),
                Expanded(
                    child: InkWell(
                        onTap: () async {
                          final t = await showTimePicker(
                              context: context, initialTime: _closingTime);
                          if (t != null) setState(() => _closingTime = t);
                        },
                        child: _buildTimeBox("Close", _closingTime))),
              ]),
              const SizedBox(height: 24),
              _buildSectionTitle("Services"),
              ..._services.asMap().entries.map((entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(children: [
                    Expanded(
                        child:
                            _buildTextField("Service", entry.value['name']!)),
                    const SizedBox(width: 8),
                    Expanded(
                        flex: 0,
                        child: SizedBox(
                            width: 80,
                            child: _buildTextField(
                                "Price", entry.value['price']!,
                                isNumeric: true))),
                    const SizedBox(width: 8),
                    Expanded(
                        flex: 0,
                        child: SizedBox(
                            width: 80,
                            child: _buildTextField(
                                "Mins", entry.value['duration']!,
                                isNumeric: true))),
                    IconButton(
                        onPressed: () => _removeService(entry.key),
                        icon: const Icon(Icons.remove_circle_outline,
                            color: Colors.red)),
                  ]))),
              TextButton.icon(
                  onPressed: _addService,
                  icon: const Icon(Icons.add, color: primaryTeal),
                  label: const Text("Add Service",
                      style: TextStyle(color: primaryTeal))),
              const SizedBox(height: 24),
              _buildSectionTitle("Staff Members"),
              ..._staff.asMap().entries.map((entry) => Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey[200]!),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildTextField(
                                "Staff Name",
                                entry.value['name']!,
                                isRequired: false,
                              ),
                            ),
                            IconButton(
                              onPressed: () => _removeStaff(entry.key),
                              icon: const Icon(Icons.remove_circle_outline,
                                  color: Colors.red),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTextField(
                                "Phone (Optional)",
                                entry.value['phone']!,
                                isPhone: true,
                                isRequired: false,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildTextField(
                                "Specialty (Optional)",
                                entry.value['specialty']!,
                                isRequired: false,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  )),
              TextButton.icon(
                  onPressed: _addStaff,
                  icon: const Icon(Icons.person_add_alt_1_rounded,
                      color: primaryTeal),
                  label: const Text("Add Staff Member",
                      style: TextStyle(color: primaryTeal))),
              const SizedBox(height: 24),
              _buildSectionTitle("Shop Photos"),
              const Text(
                  "The first image is your showcase photo. Long press to reorder.",
                  style: TextStyle(fontSize: 12, color: textGray)),
              const SizedBox(height: 12),
              _buildImageSection(),
              const SizedBox(height: 40),
              ElevatedButton(
                onPressed: _isSaving ? null : _saveShopDetails,
                style: ElevatedButton.styleFrom(
                    backgroundColor: primaryTeal,
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16))),
                child: _isSaving
                    ? const SpinKitPulsingGrid(color: Colors.white, size: 24.0)
                    : const Text("Save Shop Details",
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold)),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title,
          style: GoogleFonts.poppins(
              color: primaryTeal, fontSize: 16, fontWeight: FontWeight.w600)),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: textGray),
      filled: true,
      fillColor: const Color(0xFFF8FAFC),
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[200]!)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey[200]!)),
    );
  }

  Widget _buildTextField(String label, TextEditingController controller,
      {bool isPhone = false,
      bool isNumeric = false,
      bool isMultiline = false,
      bool isRequired = true}) {
    return TextFormField(
      controller: controller,
      keyboardType: isPhone
          ? TextInputType.phone
          : (isNumeric
              ? TextInputType.number
              : (isMultiline ? TextInputType.multiline : TextInputType.text)),
      maxLines: isMultiline ? null : 1,
      minLines: isMultiline ? 3 : 1,
      validator: isRequired
          ? (val) => val == null || val.trim().isEmpty ? "Required" : null
          : null,
      decoration: _inputDecoration(label),
    );
  }

  Widget _buildTimeBox(String label, TimeOfDay time) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[200]!)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 12, color: textGray)),
        const SizedBox(height: 4),
        Text(_formatTimeOfDay(time),
            style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.bold, color: textDark)),
      ]),
    );
  }

  Widget _buildImageSection() {
    return Column(
      children: [
        if (_galleryItems.isNotEmpty)
          SizedBox(
            height: 140,
            child: ReorderableListView(
              scrollDirection: Axis.horizontal,
              onReorder: (oldIndex, newIndex) {
                setState(() {
                  if (oldIndex < newIndex) newIndex -= 1;
                  final item = _galleryItems.removeAt(oldIndex);
                  _galleryItems.insert(newIndex, item);
                });
              },
              footer: GestureDetector(
                onTap: _pickImages,
                child: Container(
                  width: 100,
                  margin: const EdgeInsets.only(left: 8, right: 8, bottom: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: Colors.grey[300]!, style: BorderStyle.solid),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_photo_alternate,
                          color: textGray, size: 30),
                      SizedBox(height: 8),
                      Text("Add More",
                          style: TextStyle(color: textGray, fontSize: 12)),
                    ],
                  ),
                ),
              ),
              children: [
                for (int i = 0; i < _galleryItems.length; i++)
                  _ImageCard(
                    key: ValueKey(_galleryItems[i]),
                    item: _galleryItems[i],
                    isMain: i == 0,
                    onDelete: () => _removeImage(i),
                    onSetMain: i == 0 ? null : () => _setAsMainImage(i),
                  ),
              ],
            ),
          )
        else
          GestureDetector(
            onTap: _pickImages,
            child: Container(
              height: 120,
              width: double.infinity,
              decoration: BoxDecoration(
                  border: Border.all(
                      color: Colors.grey[300]!, style: BorderStyle.solid),
                  borderRadius: BorderRadius.circular(12),
                  color: const Color(0xFFF8FAFC)),
              child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add_a_photo, size: 40, color: textGray),
                    Text("Add Shop Photos", style: TextStyle(color: textGray))
                  ]),
            ),
          ),
      ],
    );
  }
}

class _ImageCard extends StatelessWidget {
  final ShopImageWrapper item;
  final bool isMain;
  final VoidCallback onDelete;
  final VoidCallback? onSetMain;

  const _ImageCard(
      {required Key key,
      required this.item,
      required this.isMain,
      required this.onDelete,
      this.onSetMain})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 130,
      margin: const EdgeInsets.only(right: 12, bottom: 10),
      child: Stack(children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: item.isNetwork
              ? CachedNetworkImage(
                  imageUrl: item.url!,
                  memCacheWidth: 400,
                  fit: BoxFit.cover,
                  height: 130,
                  width: 130,
                  placeholder: (_, __) => Container(
                    height: 130,
                    width: 130,
                    color: Colors.grey[200],
                  ),
                  errorWidget: (_, __, ___) => Container(
                    height: 130,
                    width: 130,
                    color: Colors.grey[200],
                    child: const Icon(Icons.broken_image, color: Colors.grey),
                  ),
                )
              : Image.file(item.file!,
                  fit: BoxFit.cover, height: 130, width: 130),
        ),
        if (isMain)
          Positioned(
              top: 8,
              left: 8,
              child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: const Color(0xFF147D73),
                      borderRadius: BorderRadius.circular(4)),
                  child: const Text("MAIN",
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold)))),
        Positioned(
            top: 4,
            right: 4,
            child: GestureDetector(
                onTap: onDelete,
                child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                        color: Colors.black54, shape: BoxShape.circle),
                    child: const Icon(Icons.close,
                        color: Colors.white, size: 16)))),
      ]),
    );
  }
}

class ShopImageWrapper {
  final String? url;
  final File? file;
  ShopImageWrapper({this.url, this.file});
  bool get isNetwork => url != null;
  bool get isFile => file != null;
}
