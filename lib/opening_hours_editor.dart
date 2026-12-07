import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:time_range_picker/time_range_picker.dart';

class OpeningHoursEditorPage extends StatefulWidget {
  final String shopId;
  final String? currentHours;

  const OpeningHoursEditorPage({
    super.key,
    required this.shopId,
    this.currentHours,
  });

  @override
  State<OpeningHoursEditorPage> createState() => _OpeningHoursEditorPageState();
}

class _OpeningHoursEditorPageState extends State<OpeningHoursEditorPage> {
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _parseCurrentHours();
  }

  void _parseCurrentHours() {
    if (widget.currentHours == null || widget.currentHours!.trim().isEmpty) {
      _startTime = const TimeOfDay(hour: 9, minute: 0);
      _endTime = const TimeOfDay(hour: 21, minute: 0);
      return;
    }

    final clean = widget.currentHours!.trim();
    final parts = clean.split(RegExp(r'\s*-\s*'));
    if (parts.length == 2) {
      _startTime = _parseTime(parts[0].trim());
      _endTime = _parseTime(parts[1].trim());
    }

    _startTime ??= const TimeOfDay(hour: 9, minute: 0);
    _endTime ??= const TimeOfDay(hour: 21, minute: 0);
  }

  TimeOfDay? _parseTime(String timeStr) {
    final match = RegExp(r'(\d{1,2}):(\d{2})\s*(AM|PM)?', caseSensitive: false)
        .firstMatch(timeStr);
    if (match == null) return null;

    int hour = int.tryParse(match.group(1)!) ?? 9;
    final minute = int.tryParse(match.group(2)!) ?? 0;
    final period = match.group(3)?.toUpperCase();

    if (period == 'PM' && hour != 12) hour += 12;
    if (period == 'AM' && hour == 12) hour = 0;

    return TimeOfDay(hour: hour % 24, minute: minute);
  }

  String _formatTime(TimeOfDay time) {
    final now = DateTime.now();
    final dt = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    return DateFormat('hh:mm a').format(dt).toUpperCase();
  }

  Future<void> _pickTimeRange() async {
    final range = await showTimeRangePicker(
      context: context,
      start: _startTime ?? const TimeOfDay(hour: 9, minute: 0),
      end: _endTime ?? const TimeOfDay(hour: 21, minute: 0),
      disabledColor: Colors.grey.withValues(alpha: 0.3),
      strokeWidth: 4,
      ticks: 24,
      ticksOffset: -7,
      ticksLength: 15,
      ticksColor: Colors.grey,
      backgroundColor: Colors.white,
      handlerColor: const Color(0xFF147D73),
      selectedColor: const Color(0xFF147D73).withValues(alpha: 0.2),
    );

    if (range != null && mounted) {
      setState(() {
        _startTime = range.startTime;
        _endTime = range.endTime;
      });
    }
  }

  Future<void> _save() async {
    if (_startTime == null || _endTime == null) return;

    setState(() => _isSaving = true);

    final formatted = '${_formatTime(_startTime!)} - ${_formatTime(_endTime!)}';

    try {
      await Supabase.instance.client
          .from('barber_shops')
          .update({'opening_hours': formatted}).eq('id', widget.shopId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Opening hours updated: $formatted'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, formatted);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Failed to save: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Edit Opening Hours",
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
        actions: [
          if (_isSaving)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            )
          else
            TextButton(
              onPressed: _save,
              child: Text(
                "Save",
                style: GoogleFonts.poppins(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            const SizedBox(height: 40),
            Text(
              "Your salon opens from",
              style: GoogleFonts.poppins(fontSize: 18, color: Colors.grey[700]),
            ),
            const SizedBox(height: 40),
            GestureDetector(
              onTap: _pickTimeRange,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: const Color(0xFF147D73).withValues(alpha: 0.4),
                      width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF147D73).withValues(alpha: 0.08),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                            child:
                                _TimeDisplay(time: _startTime, label: "Open")),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Icon(Icons.arrow_right_alt_rounded,
                              size: 36, color: Colors.grey),
                        ),
                        Expanded(
                            child:
                                _TimeDisplay(time: _endTime, label: "Close")),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      "Tap circle to change",
                      style: GoogleFonts.poppins(
                          fontSize: 14, color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 48),
            Text(
              "This setting applies to all days.\nPer-day customization coming soon.",
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(fontSize: 14, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _TimeDisplay({required TimeOfDay? time, required String label}) {
    return Column(
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            time?.format(context) ?? '--:--',
            style:
                GoogleFonts.poppins(fontSize: 32, fontWeight: FontWeight.w700),
          ),
        ),
        Text(label,
            style: GoogleFonts.poppins(fontSize: 14, color: Colors.grey[600])),
      ],
    );
  }
}
