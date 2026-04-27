import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/patient.dart';
import '../services/backend_api.dart';
import '../services/patient_repository.dart';

const _brand = Color(0xFF0F766E);
const _ink = Color(0xFF0F172A);
const _sub = Color(0xFF64748B);
const _line = Color(0xFFE2E8F0);
const _surface = Color(0xFFF8FAFC);
const _danger = Color(0xFFDC2626);

/// Add Patient form. Aligned with the FastAPI `PatientCreateRequest`:
///   - patient_id (9-digit ACES), required, regex `^\d{9}$`
///   - preferred_name, optional
///   - facility_id, optional (defaults to caller's facility on the server)
///
/// Anything else (DOB, language, provider) lives inside the `assessment`
/// JSON and is populated later by an intake or reassessment run, not by
/// this form. There is no separate "MRN" — the ACES ID **is** the MRN
/// in this system.
class AddPatientScreen extends StatefulWidget {
  const AddPatientScreen({super.key});

  @override
  State<AddPatientScreen> createState() => _AddPatientScreenState();
}

class _AddPatientScreenState extends State<AddPatientScreen> {
  final _form = GlobalKey<FormState>();
  final _aces = TextEditingController();
  final _preferredName = TextEditingController();
  final _facility = TextEditingController();

  bool _saving = false;
  String? _serverError;

  @override
  void dispose() {
    _aces.dispose();
    _preferredName.dispose();
    _facility.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _serverError = null;
    });
    try {
      final repo = PatientRepository.instance;
      final draft = Patient(
        patientId: _aces.text.trim(),
        preferredName: _preferredName.text.trim().isEmpty
            ? null
            : _preferredName.text.trim(),
        facilityId: _facility.text.trim().isEmpty
            ? null
            : _facility.text.trim(),
      );
      await repo.add(draft);
      if (!mounted) return;
      Navigator.of(context).pop();
    } on BackendException catch (e) {
      setState(() {
        _serverError = e.isConflict
            ? 'A patient with that ACES ID already exists.'
            : e.message;
      });
    } catch (e) {
      setState(() => _serverError = 'Could not create patient: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        foregroundColor: _ink,
        title: const Text('Add Patient',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _form,
              child: Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _line),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(),
                    const SizedBox(height: 22),
                    _label('ACES ID', required: true),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _aces,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(9),
                      ],
                      enabled: !_saving,
                      decoration: _inputDecoration(
                        hint: '9-digit Washington ACES ID — e.g. 000333000',
                        icon: Icons.badge_outlined,
                      ),
                      validator: (v) {
                        final s = v?.trim() ?? '';
                        if (s.isEmpty) return 'ACES ID is required';
                        // Use a non-raw string so $ ends the regex (anchor),
                        // not a literal $ char.
                        if (!RegExp('^\\d{9}\$').hasMatch(s)) {
                          return 'Must be exactly 9 digits';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    _label('Preferred Name'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _preferredName,
                      enabled: !_saving,
                      decoration: _inputDecoration(
                        hint: 'Display name for UI lists (e.g. "Peter")',
                        icon: Icons.person_outline_rounded,
                      ),
                      validator: (v) =>
                          (v != null && v.trim().length > 128)
                              ? 'Must be 128 characters or less'
                              : null,
                    ),
                    const SizedBox(height: 16),
                    _label('Facility'),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _facility,
                      enabled: !_saving,
                      decoration: _inputDecoration(
                        hint: 'Leave blank to use your current facility',
                        icon: Icons.local_hospital_outlined,
                      ),
                    ),
                    if (_serverError != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _danger.withValues(alpha: 0.06),
                          border: Border.all(
                              color: _danger.withValues(alpha: 0.3)),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber_rounded,
                                size: 16, color: _danger),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(_serverError!,
                                  style: const TextStyle(
                                      fontSize: 12.5, color: _danger)),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        TextButton(
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(),
                          child: const Text('Cancel',
                              style: TextStyle(color: _sub)),
                        ),
                        const Spacer(),
                        ElevatedButton.icon(
                          onPressed: _saving ? null : _submit,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.check_rounded, size: 18),
                          label: Text(_saving ? 'Saving…' : 'Create Patient'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _brand,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: _brand.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(Icons.person_add_alt_1_rounded,
              color: _brand, size: 22),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('New patient',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: _ink)),
              SizedBox(height: 3),
              Text(
                'A row will be created in the patients table. Demographics and care details get populated later by an intake (PDF) or reassessment (voice) run.',
                style: TextStyle(fontSize: 12, color: _sub, height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _label(String text, {bool required = false}) {
    return Row(
      children: [
        Text(text,
            style: const TextStyle(
                fontSize: 12, color: _ink, fontWeight: FontWeight.w700)),
        if (required) ...[
          const SizedBox(width: 4),
          const Text('*', style: TextStyle(color: _danger)),
        ],
      ],
    );
  }

  InputDecoration _inputDecoration(
      {required String hint, required IconData icon}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 13, color: _sub),
      prefixIcon: Icon(icon, size: 18, color: _sub),
      isDense: true,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      filled: true,
      fillColor: _surface,
      enabledBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _line),
        borderRadius: BorderRadius.circular(10),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _brand, width: 1.5),
        borderRadius: BorderRadius.circular(10),
      ),
      errorBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _danger),
        borderRadius: BorderRadius.circular(10),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: _danger),
        borderRadius: BorderRadius.circular(10),
      ),
    );
  }
}
