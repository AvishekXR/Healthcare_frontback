import 'package:flutter/material.dart';

import '../models/patient.dart';
import '../services/auth_service.dart';
import '../services/patient_repository.dart';
import 'home_screen.dart';
import 'patient_add_screen.dart';

const _brand = Color(0xFF0F766E);
const _brandDark = Color(0xFF115E59);
const _accent = Color(0xFF7C3AED);
const _ink = Color(0xFF0F172A);
const _sub = Color(0xFF64748B);
const _muted = Color(0xFF94A3B8);
const _line = Color(0xFFE2E8F0);
const _surface = Color(0xFFF8FAFC);
const _danger = Color(0xFFDC2626);

enum _Sort { recent, nameAsc, ageDesc }

class PatientSelectScreen extends StatefulWidget {
  const PatientSelectScreen({super.key});

  @override
  State<PatientSelectScreen> createState() => _PatientSelectScreenState();
}

class _PatientSelectScreenState extends State<PatientSelectScreen> {
  final _repo = PatientRepository.instance;
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  final LayerLink _searchLink = LayerLink();

  OverlayEntry? _dropdown;
  String _query = '';
  _Sort _sort = _Sort.recent;

  @override
  void initState() {
    super.initState();
    _repo.addListener(_onRepoChange);
    _searchFocus.addListener(_handleFocusChange);
    // Pull live patients on first paint. In stub mode this is a no-op.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _repo.refresh();
    });
  }

  @override
  void dispose() {
    _hideDropdown();
    _repo.removeListener(_onRepoChange);
    _searchFocus.removeListener(_handleFocusChange);
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onRepoChange() {
    if (mounted) {
      setState(() {});
      _dropdown?.markNeedsBuild();
    }
  }

  void _handleFocusChange() {
    if (_searchFocus.hasFocus) {
      _showDropdown();
    } else {
      Future<void>.delayed(const Duration(milliseconds: 120), _hideDropdown);
    }
  }

  void _showDropdown() {
    _hideDropdown();
    _dropdown = OverlayEntry(builder: _buildDropdown);
    Overlay.of(context).insert(_dropdown!);
  }

  void _hideDropdown() {
    _dropdown?.remove();
    _dropdown = null;
  }

  List<Patient> _visiblePatients() {
    final list = _repo.search(_query).toList();
    switch (_sort) {
      case _Sort.recent:
        list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        break;
      case _Sort.nameAsc:
        list.sort((a, b) =>
            a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase()));
        break;
      case _Sort.ageDesc:
        list.sort((a, b) => b.ageYears.compareTo(a.ageYears));
        break;
    }
    return list;
  }

  Widget _buildDropdown(BuildContext _) {
    final results = _repo.search(_query);
    return Positioned(
      width: 620,
      child: CompositedTransformFollower(
        link: _searchLink,
        showWhenUnlinked: false,
        offset: const Offset(0, 60),
        child: Material(
          elevation: 14,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _line),
            ),
            constraints: const BoxConstraints(maxHeight: 360),
            child: results.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(22),
                    child: Row(
                      children: [
                        const Icon(Icons.person_search_outlined,
                            color: _sub, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _query.isEmpty
                                ? 'Start typing to search patients.'
                                : 'No patient matches "$_query".',
                            style:
                                const TextStyle(color: _sub, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
                        child: Row(
                          children: [
                            const Icon(Icons.bolt_rounded,
                                size: 14, color: _brand),
                            const SizedBox(width: 6),
                            Text(
                              _query.isEmpty
                                  ? 'Quick pick'
                                  : '${results.length} match${results.length == 1 ? "" : "es"}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: _brand,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.4),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          shrinkWrap: true,
                          itemCount: results.length,
                          separatorBuilder: (_, __) =>
                              const Divider(height: 1, color: _line),
                          itemBuilder: (_, i) {
                            final p = results[i];
                            return InkWell(
                              onTap: () => _onPick(p),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 10),
                                child: Row(
                                  children: [
                                    _Avatar(patient: p, size: 38),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(p.fullName,
                                              style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w800,
                                                  color: _ink)),
                                          const SizedBox(height: 2),
                                          Text(
                                            'ACES ${p.aces}  ·  ${p.primaryLanguage}  ·  Age ${p.ageYears}',
                                            style: const TextStyle(
                                                fontSize: 11.5, color: _sub),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.arrow_forward_rounded,
                                        color: _sub, size: 18),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  void _onPick(Patient p) {
    _searchFocus.unfocus();
    _hideDropdown();
    _openPatient(p);
  }

  void _openPatient(Patient p) {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, __, ___) => HomeScreen(patient: p),
        transitionsBuilder: (_, anim, __, child) {
          return FadeTransition(
            opacity: anim,
            child: SlideTransition(
              position: Tween(
                      begin: const Offset(0.02, 0), end: Offset.zero)
                  .animate(CurvedAnimation(
                      parent: anim, curve: Curves.easeOutCubic)),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Future<void> _openAddPatient() async {
    _searchFocus.unfocus();
    _hideDropdown();
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AddPatientScreen()),
    );
  }

  Future<void> _confirmDelete(Patient p) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _DeleteDialog(patient: p),
    );
    if (confirmed != true) return;
    _repo.remove(p.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: _ink,
        content: Row(
          children: [
            const Icon(Icons.delete_outline_rounded,
                color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Text('${p.fullName} removed from directory.',
                style: const TextStyle(color: Colors.white)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final patients = _visiblePatients();
    final all = _repo.all;
    final totalDocs =
        all.fold<int>(0, (acc, p) => acc + p.documents.length);
    final totalRecs =
        all.fold<int>(0, (acc, p) => acc + p.recordings.length);
    return Scaffold(
      backgroundColor: _surface,
      body: Stack(
        children: [
          const _BackgroundWash(),
          SafeArea(
            child: SingleChildScrollView(
              padding:
                  const EdgeInsets.fromLTRB(32, 24, 32, 40),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _HeaderBar(onAddPatient: _openAddPatient),
                      const SizedBox(height: 24),
                      _HeroCard(
                        totalPatients: all.length,
                        totalDocuments: totalDocs,
                        totalRecordings: totalRecs,
                        onAddPatient: _openAddPatient,
                      ),
                      const SizedBox(height: 24),
                      _KpiStrip(
                        totalPatients: all.length,
                        totalDocuments: totalDocs,
                        totalRecordings: totalRecs,
                        updatedToday: all
                            .where((p) =>
                                DateTime.now()
                                    .difference(p.updatedAt)
                                    .inHours <
                                24)
                            .length,
                      ),
                      const SizedBox(height: 28),
                      _SearchBar(
                        controller: _searchCtrl,
                        focusNode: _searchFocus,
                        link: _searchLink,
                        onChanged: (v) {
                          setState(() => _query = v);
                          _dropdown?.markNeedsBuild();
                        },
                      ),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          const Text('Patients',
                              style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: _ink,
                                  letterSpacing: -0.3)),
                          const SizedBox(width: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: _brand.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text('${patients.length}',
                                style: const TextStyle(
                                    color: _brand,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12)),
                          ),
                          const Spacer(),
                          _SortDropdown(
                            value: _sort,
                            onChanged: (s) =>
                                setState(() => _sort = s),
                          ),
                          const SizedBox(width: 10),
                          TextButton.icon(
                            onPressed: _openAddPatient,
                            icon: const Icon(
                                Icons.person_add_alt_1_rounded,
                                size: 18,
                                color: _brand),
                            label: const Text('Add Patient',
                                style: TextStyle(
                                    color: _brand,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      if (patients.isEmpty)
                        _EmptyState(onAddPatient: _openAddPatient)
                      else
                        LayoutBuilder(builder: (ctx, c) {
                          final cols = c.maxWidth > 1140
                              ? 3
                              : c.maxWidth > 760
                                  ? 2
                                  : 1;
                          return GridView.builder(
                            shrinkWrap: true,
                            physics:
                                const NeverScrollableScrollPhysics(),
                            itemCount: patients.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              crossAxisSpacing: 18,
                              mainAxisSpacing: 18,
                              mainAxisExtent: 214,
                            ),
                            itemBuilder: (_, i) => _PatientCard(
                              patient: patients[i],
                              onTap: () => _openPatient(patients[i]),
                              onDelete: () =>
                                  _confirmDelete(patients[i]),
                            ),
                          );
                        }),
                      const SizedBox(height: 32),
                      const _FooterNote(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/* ===================== BACKGROUND WASH ===================== */

class _BackgroundWash extends StatelessWidget {
  const _BackgroundWash();
  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned(
            top: -140,
            right: -160,
            child: Container(
              width: 440,
              height: 440,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _brand.withValues(alpha: 0.14),
                    _brand.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -200,
            left: -140,
            child: Container(
              width: 500,
              height: 500,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    _accent.withValues(alpha: 0.08),
                    _accent.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/* ===================== HEADER BAR ===================== */

class _HeaderBar extends StatelessWidget {
  final VoidCallback onAddPatient;
  const _HeaderBar({required this.onAddPatient});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [_brand, _brandDark]),
            borderRadius: BorderRadius.circular(13),
            boxShadow: [
              BoxShadow(
                color: _brand.withValues(alpha: 0.28),
                blurRadius: 14,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(Icons.medical_services_rounded,
              color: Colors.white, size: 22),
        ),
        const SizedBox(width: 14),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('CarePlan Automation',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                    letterSpacing: -0.3)),
            Text('HIPAA-compliant intake workspace',
                style: TextStyle(fontSize: 12, color: _sub)),
          ],
        ),
        const Spacer(),
        const _EncryptionBadge(),
        const SizedBox(width: 12),
        const _UserMenu(),
        const SizedBox(width: 12),
        ElevatedButton.icon(
          onPressed: onAddPatient,
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
          label: const Text('Add Patient'),
          style: ElevatedButton.styleFrom(
            backgroundColor: _brand,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(
                horizontal: 18, vertical: 14),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }
}

class _EncryptionBadge extends StatelessWidget {
  const _EncryptionBadge();
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: const [
          Icon(Icons.shield_moon_rounded, size: 14, color: _brand),
          SizedBox(width: 7),
          Text('HIPAA · SSE-KMS',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _brand)),
        ],
      ),
    );
  }
}

/* ===================== HERO ===================== */

class _HeroCard extends StatelessWidget {
  final int totalPatients;
  final int totalDocuments;
  final int totalRecordings;
  final VoidCallback onAddPatient;
  const _HeroCard({
    required this.totalPatients,
    required this.totalDocuments,
    required this.totalRecordings,
    required this.onAddPatient,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(30),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_brand, _brandDark, Color(0xFF0B3B3A)],
        ),
        boxShadow: [
          BoxShadow(
            color: _brand.withValues(alpha: 0.28),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -40,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Positioned(
            right: 40,
            bottom: -60,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.shield_moon_rounded,
                                  color: Colors.white, size: 12),
                              SizedBox(width: 6),
                              Text('PATIENT DIRECTORY',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color:
                                Colors.greenAccent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              _BlinkingDot(),
                              SizedBox(width: 6),
                              Text('LIVE',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1.2)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Choose a patient\nto open their profile.',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 32,
                          height: 1.15,
                          letterSpacing: -0.6,
                          fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '$totalPatients patients · $totalDocuments documents · $totalRecordings voice recordings.\nEvery upload is encrypted under the patient’s own S3 prefix.',
                      style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13.5,
                          height: 1.55),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: onAddPatient,
                          icon: const Icon(
                              Icons.person_add_alt_1_rounded,
                              size: 18),
                          label: const Text('Add Patient'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: _brand,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: () {},
                          icon: const Icon(
                              Icons.menu_book_rounded, size: 18),
                          label: const Text('View Protocols'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: BorderSide(
                                color: Colors.white
                                    .withValues(alpha: 0.5)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 14),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.health_and_safety_rounded,
                        color: Colors.white, size: 70),
                    const SizedBox(height: 10),
                    Text('$totalPatients',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w900,
                            height: 1.0)),
                    const Text('patients on file',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BlinkingDot extends StatefulWidget {
  const _BlinkingDot();
  @override
  State<_BlinkingDot> createState() => _BlinkingDotState();
}

class _BlinkingDotState extends State<_BlinkingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Color.lerp(
              const Color(0xFF34D399), Colors.white, _c.value),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF34D399).withValues(alpha: 0.6),
              blurRadius: 8,
              spreadRadius: 1,
            ),
          ],
        ),
      ),
    );
  }
}

/* ===================== KPI STRIP ===================== */

class _KpiStrip extends StatelessWidget {
  final int totalPatients;
  final int totalDocuments;
  final int totalRecordings;
  final int updatedToday;
  const _KpiStrip({
    required this.totalPatients,
    required this.totalDocuments,
    required this.totalRecordings,
    required this.updatedToday,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      _Kpi(
          icon: Icons.groups_2_rounded,
          tone: _brand,
          label: 'Total patients',
          value: '$totalPatients'),
      _Kpi(
          icon: Icons.description_outlined,
          tone: _accent,
          label: 'Documents',
          value: '$totalDocuments'),
      _Kpi(
          icon: Icons.graphic_eq_rounded,
          tone: const Color(0xFF059669),
          label: 'Recordings',
          value: '$totalRecordings'),
      _Kpi(
          icon: Icons.schedule_rounded,
          tone: const Color(0xFFF59E0B),
          label: 'Updated today',
          value: '$updatedToday'),
    ];
    return LayoutBuilder(builder: (_, c) {
      final wide = c.maxWidth > 780;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          for (final k in items)
            SizedBox(
              width: wide ? (c.maxWidth - 14 * 3) / 4 : c.maxWidth,
              child: k,
            ),
        ],
      );
    });
  }
}

class _Kpi extends StatelessWidget {
  final IconData icon;
  final Color tone;
  final String label;
  final String value;
  const _Kpi({
    required this.icon,
    required this.tone,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: tone, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11.5,
                        color: _sub,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.3)),
                const SizedBox(height: 3),
                Text(value,
                    style: const TextStyle(
                        fontSize: 22,
                        color: _ink,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        letterSpacing: -0.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ===================== SEARCH BAR ===================== */

class _SearchBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final LayerLink link;
  final ValueChanged<String> onChanged;
  const _SearchBar({
    required this.controller,
    required this.focusNode,
    required this.link,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: link,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.035),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            const SizedBox(width: 18),
            const Icon(Icons.search_rounded, color: _sub, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                onChanged: onChanged,
                style: const TextStyle(fontSize: 14, color: _ink),
                decoration: const InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  hintText:
                      'Search a patient by name, ACES ID, or language…',
                  hintStyle: TextStyle(color: _sub, fontSize: 14),
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: _sub),
                onPressed: () {
                  controller.clear();
                  onChanged('');
                },
              ),
            const SizedBox(width: 4),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 10),
              padding: const EdgeInsets.symmetric(
                  horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _line),
              ),
              child: const Text('⌘K',
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: _sub)),
            ),
          ],
        ),
      ),
    );
  }
}

/* ===================== SORT DROPDOWN ===================== */

class _SortDropdown extends StatelessWidget {
  final _Sort value;
  final ValueChanged<_Sort> onChanged;
  const _SortDropdown({required this.value, required this.onChanged});

  String _label(_Sort s) {
    switch (s) {
      case _Sort.recent:
        return 'Recently updated';
      case _Sort.nameAsc:
        return 'Name (A → Z)';
      case _Sort.ageDesc:
        return 'Age (oldest first)';
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_Sort>(
      initialValue: value,
      onSelected: onChanged,
      tooltip: 'Sort',
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12)),
      itemBuilder: (_) => [
        for (final s in _Sort.values)
          PopupMenuItem(
            value: s,
            child: Row(
              children: [
                Icon(
                  s == value
                      ? Icons.check_rounded
                      : Icons.remove_rounded,
                  color: s == value ? _brand : Colors.transparent,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Text(_label(s),
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
      ],
      child: Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sort_rounded, size: 14, color: _sub),
            const SizedBox(width: 6),
            Text(_label(value),
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: _ink)),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded,
                size: 16, color: _sub),
          ],
        ),
      ),
    );
  }
}

/* ===================== PATIENT CARD ===================== */

class _PatientCard extends StatefulWidget {
  final Patient patient;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  const _PatientCard({
    required this.patient,
    required this.onTap,
    required this.onDelete,
  });

  @override
  State<_PatientCard> createState() => _PatientCardState();
}

class _PatientCardState extends State<_PatientCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: _hover
                  ? p.avatarColor.withValues(alpha: 0.55)
                  : _line),
          boxShadow: [
            BoxShadow(
              color: _hover
                  ? p.avatarColor.withValues(alpha: 0.20)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: _hover ? 26 : 12,
              offset: Offset(0, _hover ? 12 : 5),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Avatar(patient: p, size: 54),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(p.fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: _ink,
                                    letterSpacing: -0.2)),
                            const SizedBox(height: 3),
                            Text('ACES ${p.aces}',
                                style: const TextStyle(
                                    fontSize: 12,
                                    color: _sub,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 6),
                            Text(
                              p.providerName ??
                                  'Primary: ${p.primaryLanguage}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11.5, color: _muted),
                            ),
                          ],
                        ),
                      ),
                      _CardMenu(
                        onOpen: widget.onTap,
                        onDelete: widget.onDelete,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _Chip(
                          icon: Icons.cake_outlined,
                          label: 'Age ${p.ageYears}'),
                      const SizedBox(width: 6),
                      _Chip(
                          icon: Icons.language_rounded,
                          label: p.primaryLanguage),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: _surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: _line),
                    ),
                    child: Row(
                      children: [
                        _MiniStat(
                            icon: Icons.description_outlined,
                            value: '${p.documents.length}',
                            label: 'docs'),
                        const SizedBox(width: 16),
                        _MiniStat(
                            icon: Icons.graphic_eq_rounded,
                            value: '${p.recordings.length}',
                            label: 'audio'),
                        const Spacer(),
                        Icon(Icons.schedule_rounded,
                            size: 12,
                            color: _sub.withValues(alpha: 0.8)),
                        const SizedBox(width: 4),
                        Text(_relativeDate(p.updatedAt),
                            style: const TextStyle(
                                fontSize: 11,
                                color: _sub,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardMenu extends StatelessWidget {
  final VoidCallback onOpen;
  final VoidCallback onDelete;
  const _CardMenu({required this.onOpen, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'More actions',
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12)),
      onSelected: (v) {
        if (v == 'open') onOpen();
        if (v == 'delete') onDelete();
      },
      itemBuilder: (_) => const [
        PopupMenuItem(
          value: 'open',
          child: Row(
            children: [
              Icon(Icons.open_in_new_rounded,
                  size: 16, color: _brand),
              SizedBox(width: 10),
              Text('Open profile',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _ink)),
            ],
          ),
        ),
        PopupMenuDivider(height: 6),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete_outline_rounded,
                  size: 16, color: _danger),
              SizedBox(width: 10),
              Text('Delete patient',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: _danger)),
            ],
          ),
        ),
      ],
      child: Container(
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _surface,
          border: Border.all(color: _line),
          borderRadius: BorderRadius.circular(9),
        ),
        child: const Icon(Icons.more_horiz_rounded,
            size: 18, color: _sub),
      ),
    );
  }
}

/* ===================== DELETE DIALOG ===================== */

class _DeleteDialog extends StatelessWidget {
  final Patient patient;
  const _DeleteDialog({required this.patient});

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.warning_amber_rounded,
                        color: _danger, size: 22),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Text('Delete patient?',
                        style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: _ink)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'This will remove ${patient.fullName} (ACES ${patient.aces}) from the directory along with ${patient.documents.length} document(s) and ${patient.recordings.length} recording(s).',
                style: const TextStyle(
                    fontSize: 13, color: _sub, height: 1.5),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _line),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        size: 14, color: _sub),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'S3 objects under patients/${patient.id}/ remain for audit and are purged separately per retention policy.',
                        style: const TextStyle(
                            fontSize: 11.5, color: _sub, height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel',
                        style: TextStyle(
                            color: _sub,
                            fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: const Icon(Icons.delete_outline_rounded,
                        size: 16),
                    label: const Text('Delete patient'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _danger,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 13),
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
    );
  }
}

/* ===================== EMPTY STATE ===================== */

class _EmptyState extends StatelessWidget {
  final VoidCallback onAddPatient;
  const _EmptyState({required this.onAddPatient});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(48),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: _brand.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(Icons.person_search_outlined,
                color: _brand, size: 32),
          ),
          const SizedBox(height: 14),
          const Text('No patients match your filters',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _ink)),
          const SizedBox(height: 6),
          const Text(
            'Try clearing the search, changing the sort, or adding a new patient.',
            style: TextStyle(fontSize: 13, color: _sub),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: onAddPatient,
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: const Text('Add Patient'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _brand,
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(
                  horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }
}

/* ===================== FOOTER NOTE ===================== */

class _FooterNote extends StatelessWidget {
  const _FooterNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          const Icon(Icons.verified_user_rounded,
              size: 16, color: _brand),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'All patient data is encrypted at rest (AWS KMS, SSE-KMS) and in transit (TLS 1.2+). '
              'Access is scoped per patient and audited. Press ⌘K to search.',
              style: TextStyle(
                  fontSize: 11.5,
                  color: _sub.withValues(alpha: 0.95),
                  height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/* ===================== SMALL BITS ===================== */

class _Avatar extends StatelessWidget {
  final Patient patient;
  final double size;
  const _Avatar({required this.patient, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            patient.avatarColor,
            Color.lerp(patient.avatarColor, Colors.black, 0.28)!,
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: patient.avatarColor.withValues(alpha: 0.28),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(
        patient.initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.36,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  const _Chip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _surface,
        border: Border.all(color: _line),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: _sub),
          const SizedBox(width: 5),
          Text(label,
              style: const TextStyle(
                  fontSize: 11.5,
                  color: _ink,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _MiniStat(
      {required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: _sub),
        const SizedBox(width: 4),
        Text(value,
            style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: _ink)),
        const SizedBox(width: 3),
        Text(label, style: const TextStyle(fontSize: 11.5, color: _sub)),
      ],
    );
  }
}

String _relativeDate(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  if (diff.inDays < 30) return '${(diff.inDays / 7).floor()}w ago';
  return '${(diff.inDays / 30).floor()}mo ago';
}

/* ===================== USER MENU (signed-in clinician) ===================== */

class _UserMenu extends StatelessWidget {
  const _UserMenu();

  Future<void> _confirmSignOut(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('Sign out?',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: const Text(
            'Your session will be terminated and any unsaved work will be lost. PHI access will be revoked until you sign in again.',
            style: TextStyle(fontSize: 13, height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel',
                  style: TextStyle(color: _sub, fontWeight: FontWeight.w700))),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.logout_rounded, size: 16),
            label: const Text('Sign out'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _brand,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ],
      ),
    );
    if (ok == true) await AuthService.instance.signOut(reason: 'manual');
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AuthService.instance,
      builder: (_, __) {
        final user = AuthService.instance.currentUser;
        if (user == null) return const SizedBox.shrink();
        return PopupMenuButton<String>(
          tooltip: 'Account',
          position: PopupMenuPosition.under,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12)),
          offset: const Offset(0, 8),
          onSelected: (v) {
            if (v == 'signout') _confirmSignOut(context);
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              enabled: false,
              padding: EdgeInsets.zero,
              child: Container(
                width: 240,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(8)),
                  border: Border(bottom: BorderSide(color: _line)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: _brand,
                      child: Text(user.initials,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 12)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(user.fullName,
                              style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _ink)),
                          const SizedBox(height: 2),
                          Text('@${user.username}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 11, color: _sub)),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _brand.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(user.roleLabel,
                                style: const TextStyle(
                                    fontSize: 10,
                                    color: _brand,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const PopupMenuItem(
              enabled: false,
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, size: 14, color: _sub),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '15-min idle auto-logout',
                      style: TextStyle(fontSize: 11, color: _sub),
                    ),
                  ),
                ],
              ),
            ),
            const PopupMenuDivider(height: 6),
            const PopupMenuItem(
              value: 'signout',
              child: Row(
                children: [
                  Icon(Icons.logout_rounded, size: 16, color: Color(0xFFDC2626)),
                  SizedBox(width: 10),
                  Text('Sign out',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFDC2626))),
                ],
              ),
            ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: _line),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 12,
                  backgroundColor: _brand,
                  child: Text(user.initials,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 10)),
                ),
                const SizedBox(width: 8),
                Text(user.fullName.split(' ').first,
                    style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _ink)),
                const SizedBox(width: 6),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    size: 16, color: _sub),
              ],
            ),
          ),
        );
      },
    );
  }
}
