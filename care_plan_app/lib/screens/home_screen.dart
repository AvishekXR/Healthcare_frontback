import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import '../models/patient.dart';
import '../services/patient_repository.dart';
import '../services/s3_service.dart';
import 'care_plan_template_screen.dart';
import 'voice_recording_screen.dart';

const _brand = Color(0xFF0F766E);
const _brandDark = Color(0xFF115E59);
const _accent = Color(0xFF7C3AED);
const _ink = Color(0xFF0F172A);
const _sub = Color(0xFF64748B);
const _surface = Color(0xFFF8FAFC);
const _line = Color(0xFFE2E8F0);

class HomeScreen extends StatefulWidget {
  final Patient patient;
  const HomeScreen({super.key, required this.patient});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = PatientRepository.instance;
  final _s3 = S3Service.instance;

  bool _uploadingDoc = false;

  Patient get patient => _repo.byId(widget.patient.id) ?? widget.patient;

  @override
  void initState() {
    super.initState();
    _repo.addListener(_onRepoChange);
  }

  @override
  void dispose() {
    _repo.removeListener(_onRepoChange);
    super.dispose();
  }

  void _onRepoChange() {
    if (mounted) setState(() {});
  }

  Future<void> _pickDocument() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'doc', 'docx', 'txt'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final f = result.files.single;
    final bytes = f.bytes;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read file bytes.')),
      );
      return;
    }
    setState(() => _uploadingDoc = true);
    try {
      final doc = await _s3.uploadDocument(
        patientId: patient.id,
        filename: f.name,
        bytes: bytes,
        mimeType: _mimeFor(f.name),
      );
      _repo.addDocument(patient.id, doc);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Encrypted upload complete: ${doc.filename}'),
          backgroundColor: _brand,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Upload failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _uploadingDoc = false);
    }
  }

  Future<void> _openVoiceRecorder() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => VoiceRecordingScreen(patient: patient),
      ),
    );
    // The recorder screen pushes the new VoiceRecording into the repository
    // itself; this rebuild just refreshes counts on the dashboard.
    if (mounted) setState(() {});
  }

  void _openTemplate() {
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (_, __, ___) =>
            CarePlanTemplateScreen(patient: patient),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(
          opacity: anim,
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width > 1000;
    return Scaffold(
      backgroundColor: _surface,
      body: SafeArea(
        child: Row(
          children: [
            if (wide) _Sidebar(patient: patient),
            Expanded(
              child: Column(
                children: [
                  _TopBar(patient: patient),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(32, 24, 32, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _PatientHero(patient: patient),
                          const SizedBox(height: 24),
                          _StatsRow(
                            documents: patient.documents.length,
                            recordings: patient.recordings.length,
                          ),
                          const SizedBox(height: 28),
                          const _SectionHeading(
                            title: 'Intake Workflow',
                            subtitle:
                                'Upload, record, or open the template. Every file is written to the patient’s encrypted S3 prefix.',
                          ),
                          const SizedBox(height: 18),
                          _ActionCards(
                            uploadingDoc: _uploadingDoc,
                            latestDoc: patient.documents.isEmpty
                                ? null
                                : patient.documents.first,
                            onPickDoc: _pickDocument,
                            onOpenRecorder: _openVoiceRecorder,
                            onOpenTemplate: _openTemplate,
                          ),
                          const SizedBox(height: 32),
                          _DocumentsSection(patient: patient, s3: _s3),
                          const SizedBox(height: 28),
                          _RecordingsSection(patient: patient),
                          const SizedBox(height: 32),
                          const _PipelinePreview(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _mimeFor(String name) {
    final ext = name.split('.').last.toLowerCase();
    switch (ext) {
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'txt':
        return 'text/plain';
      default:
        return 'application/octet-stream';
    }
  }
}

/* =============== SIDEBAR =============== */

class _Sidebar extends StatelessWidget {
  final Patient patient;
  const _Sidebar({required this.patient});

  static const _items = [
    (Icons.dashboard_rounded, 'Dashboard'),
    (Icons.folder_open_rounded, 'Documents'),
    (Icons.mic_none_rounded, 'Voice Sessions'),
    (Icons.description_rounded, 'Care Plans'),
    (Icons.analytics_outlined, 'Analytics'),
    (Icons.settings_outlined, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: _line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
            child: InkWell(
              onTap: () => Navigator.of(context).maybePop(),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [_brand, _brandDark],
                        ),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.medical_services_rounded,
                          color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('CarePlan',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: _ink)),
                        Text('Automation Suite',
                            style:
                                TextStyle(fontSize: 11, color: _sub)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
            child: InkWell(
              onTap: () => Navigator.of(context).maybePop(),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 9),
                decoration: BoxDecoration(
                  color: _surface,
                  border: Border.all(color: _line),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.arrow_back_rounded,
                        size: 16, color: _sub),
                    const SizedBox(width: 8),
                    Text('Back to patients',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _ink.withValues(alpha: 0.7))),
                  ],
                ),
              ),
            ),
          ),
          for (int i = 0; i < _items.length; i++)
            _NavItem(
              icon: _items[i].$1,
              label: _items[i].$2,
              selected: i == 0,
              onTap: () {},
            ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_brand, _brandDark],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lock_rounded,
                      color: Colors.white, size: 18),
                  const SizedBox(height: 8),
                  const Text('HIPAA · SSE-KMS',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(
                    'All PHI for ${patient.firstName} is written under patients/${patient.id}/ with envelope encryption.',
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        height: 1.4),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color:
                  selected ? const Color(0xFFECFDF5) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(icon,
                    size: 18,
                    color:
                        selected ? _brand : const Color(0xFF94A3B8)),
                const SizedBox(width: 12),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? _brand : const Color(0xFF475569),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/* =============== TOP BAR =============== */

class _TopBar extends StatelessWidget {
  final Patient patient;
  const _TopBar({required this.patient});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(32, 14, 32, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back to patients',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: _ink),
          ),
          const SizedBox(width: 4),
          _Avatar(patient: patient, size: 34),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(patient.fullName,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: _ink)),
              Text('ACES ${patient.aces} · Age ${patient.ageYears}',
                  style: const TextStyle(fontSize: 11, color: _sub)),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _surface,
              border: Border.all(color: _line),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: const [
                Icon(Icons.lock_rounded, size: 14, color: _brand),
                SizedBox(width: 6),
                Text('Encrypted (SSE-KMS)',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: _brand)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _line),
            ),
            child: const Icon(Icons.notifications_none_rounded,
                size: 20, color: _ink),
          ),
        ],
      ),
    );
  }
}

/* =============== HERO =============== */

class _PatientHero extends StatelessWidget {
  final Patient patient;
  const _PatientHero({required this.patient});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            patient.avatarColor,
            Color.lerp(patient.avatarColor, Colors.black, 0.3)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: patient.avatarColor.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          _Avatar(patient: patient, size: 76, radiusScale: 0.22),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'PATIENT · ACES ${patient.aces}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2),
                  ),
                ),
                const SizedBox(height: 12),
                Text(patient.fullName,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        height: 1.2,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(
                  '${_formatDate(patient.dateOfBirth)} · Age ${patient.ageYears} · ${patient.primaryLanguage}${patient.providerName == null ? "" : " · ${patient.providerName}"}',
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 13,
                      height: 1.55),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final Patient patient;
  final double size;
  final double radiusScale;
  const _Avatar(
      {required this.patient, required this.size, this.radiusScale = 0.28});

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
            Colors.white.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.12),
          ],
        ),
        borderRadius: BorderRadius.circular(size * radiusScale),
        border: Border.all(
            color: Colors.white.withValues(alpha: 0.35), width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        patient.initials,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.34,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

/* =============== STATS =============== */

class _StatsRow extends StatelessWidget {
  final int documents;
  final int recordings;
  const _StatsRow(
      {required this.documents, required this.recordings});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _StatCard(
            label: 'Documents',
            value: '$documents uploaded',
            icon: Icons.insert_drive_file_outlined,
            tone: _brand,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _StatCard(
            label: 'Voice Recordings',
            value: '$recordings on file',
            icon: Icons.mic_none_rounded,
            tone: _sub,
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: _StatCard(
            label: 'Template',
            value: 'v2024 ready',
            icon: Icons.description_outlined,
            tone: _accent,
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: _StatCard(
            label: 'Storage',
            value: 'S3 · SSE-KMS',
            icon: Icons.cloud_done_outlined,
            tone: Color(0xFF059669),
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color tone;
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: tone.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: tone),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11,
                        color: _sub,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5)),
                const SizedBox(height: 3),
                Text(value,
                    style: const TextStyle(
                        fontSize: 15,
                        color: _ink,
                        fontWeight: FontWeight.w700),
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* =============== SECTION HEADING =============== */

class _SectionHeading extends StatelessWidget {
  final String title, subtitle;
  const _SectionHeading({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 20, fontWeight: FontWeight.w800, color: _ink)),
        const SizedBox(height: 4),
        Text(subtitle,
            style: const TextStyle(fontSize: 13, color: _sub)),
      ],
    );
  }
}

/* =============== ACTION CARDS =============== */

class _ActionCards extends StatelessWidget {
  final bool uploadingDoc;
  final CareDocument? latestDoc;
  final VoidCallback onPickDoc;
  final VoidCallback onOpenRecorder;
  final VoidCallback onOpenTemplate;
  const _ActionCards({
    required this.uploadingDoc,
    required this.latestDoc,
    required this.onPickDoc,
    required this.onOpenRecorder,
    required this.onOpenTemplate,
  });

  @override
  Widget build(BuildContext context) {
    final cards = [
      _ActionCard(
        step: '01',
        icon: Icons.cloud_upload_outlined,
        iconColor: _brand,
        title: 'Upload Document',
        subtitle:
            'PDF, DOC, DOCX or TXT. Stored encrypted in S3 under this patient’s prefix.',
        primaryLabel: uploadingDoc
            ? 'Uploading…'
            : latestDoc == null
                ? 'Choose File'
                : 'Replace File',
        statusLabel: latestDoc?.filename,
        statusDetail: latestDoc == null
            ? null
            : '${_formatSize(latestDoc!.sizeBytes)} · ${_relative(latestDoc!.uploadedAt)}',
        busy: uploadingDoc,
        onPrimary: uploadingDoc ? null : onPickDoc,
      ),
      _ActionCard(
        step: '02',
        icon: Icons.mic_rounded,
        iconColor: const Color(0xFF059669),
        title: 'Record Voice',
        subtitle:
            'Capture intake audio and upload it directly to the patient’s encrypted S3 audio prefix.',
        primaryLabel: 'Start Recording',
        statusLabel: 'Audio · SSE-KMS',
        statusDetail: 'Transcription happens server-side after upload',
        onPrimary: onOpenRecorder,
      ),
      _ActionCard(
        step: '03',
        icon: Icons.description_outlined,
        iconColor: _accent,
        title: 'Care Plan Template',
        subtitle:
            'Open the structured Negotiated Care Plan for this patient and export the final PDF.',
        primaryLabel: 'Open Template',
        statusLabel: 'Template v2024',
        statusDetail: 'Auto-fill via LLM',
        onPrimary: onOpenTemplate,
      ),
    ];
    return LayoutBuilder(builder: (ctx, c) {
      final isWide = c.maxWidth > 900;
      if (isWide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              Expanded(child: cards[i]),
              if (i != cards.length - 1) const SizedBox(width: 18),
            ],
          ],
        );
      }
      return Column(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            cards[i],
            if (i != cards.length - 1) const SizedBox(height: 16),
          ],
        ],
      );
    });
  }
}

class _ActionCard extends StatefulWidget {
  final String step;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final String primaryLabel;
  final String? statusLabel;
  final String? statusDetail;
  final bool busy;
  final VoidCallback? onPrimary;

  const _ActionCard({
    required this.step,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.primaryLabel,
    required this.onPrimary,
    this.statusLabel,
    this.statusDetail,
    this.busy = false,
  });

  @override
  State<_ActionCard> createState() => _ActionCardState();
}

class _ActionCardState extends State<_ActionCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: _hover
                  ? widget.iconColor.withValues(alpha: 0.6)
                  : _line),
          boxShadow: [
            BoxShadow(
              color: _hover
                  ? widget.iconColor.withValues(alpha: 0.18)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: _hover ? 24 : 12,
              offset: Offset(0, _hover ? 10 : 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: widget.iconColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(widget.icon, color: widget.iconColor, size: 24),
                ),
                const Spacer(),
                Text(widget.step,
                    style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color:
                            widget.iconColor.withValues(alpha: 0.22))),
              ],
            ),
            const SizedBox(height: 14),
            Text(widget.title,
                style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _ink)),
            const SizedBox(height: 6),
            Text(widget.subtitle,
                style: const TextStyle(
                    fontSize: 12.5, color: _sub, height: 1.5)),
            const SizedBox(height: 16),
            if (widget.statusLabel != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 10),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: widget.iconColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                      color:
                          widget.iconColor.withValues(alpha: 0.2)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.statusLabel!,
                        style: TextStyle(
                            color: widget.iconColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis),
                    if (widget.statusDetail != null) ...[
                      const SizedBox(height: 2),
                      Text(widget.statusDetail!,
                          style: const TextStyle(
                              color: _sub, fontSize: 11)),
                    ],
                  ],
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: widget.onPrimary,
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.iconColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                  elevation: 0,
                  disabledBackgroundColor:
                      widget.iconColor.withValues(alpha: 0.5),
                  disabledForegroundColor: Colors.white,
                ),
                child: widget.busy
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(widget.primaryLabel,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 13)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  final Color color;
  const _PulseDot({required this.color});
  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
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
      builder: (_, __) {
        final t = _c.value;
        return Container(
          width: 40 + 20 * t,
          height: 40 + 20 * t,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: (1 - t) * 0.35),
          ),
        );
      },
    );
  }
}

/* =============== DOCUMENTS =============== */

class _DocumentsSection extends StatelessWidget {
  final Patient patient;
  final S3Service s3;
  const _DocumentsSection({required this.patient, required this.s3});

  @override
  Widget build(BuildContext context) {
    final docs = patient.documents;
    return _Panel(
      icon: Icons.folder_open_rounded,
      title: 'Documents',
      subtitle:
          '${docs.length} file(s) · stored under patients/${patient.id}/documents/',
      child: docs.isEmpty
          ? const _EmptyHint(
              icon: Icons.cloud_upload_outlined,
              text: 'No documents yet. Upload a PDF to begin the pipeline.',
            )
          : Column(
              children: [
                for (int i = 0; i < docs.length; i++) ...[
                  _DocumentRow(doc: docs[i], s3: s3),
                  if (i != docs.length - 1)
                    const Divider(height: 1, color: _line),
                ],
              ],
            ),
    );
  }
}

class _DocumentRow extends StatelessWidget {
  final CareDocument doc;
  final S3Service s3;
  const _DocumentRow({required this.doc, required this.s3});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _brand.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.picture_as_pdf_outlined,
                color: _brand, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(doc.filename,
                    style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _ink)),
                const SizedBox(height: 3),
                Text(
                  '${_formatSize(doc.sizeBytes)} · ${_relative(doc.uploadedAt)} · ${doc.s3Key}',
                  style: const TextStyle(fontSize: 11, color: _sub),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () {
              final url = s3.presignedUrl(doc.s3Key);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Presigned URL: $url')),
              );
            },
            icon: const Icon(Icons.download_rounded, size: 16),
            label: const Text('Download'),
            style: OutlinedButton.styleFrom(
              foregroundColor: _brand,
              side: const BorderSide(color: _brand),
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }
}

/* =============== RECORDINGS =============== */

class _RecordingsSection extends StatelessWidget {
  final Patient patient;
  const _RecordingsSection({required this.patient});

  @override
  Widget build(BuildContext context) {
    final recs = patient.recordings;
    return _Panel(
      icon: Icons.graphic_eq_rounded,
      title: 'Voice Recordings',
      subtitle:
          '${recs.length} clip(s) · stored under patients/${patient.id}/audio/',
      child: recs.isEmpty
          ? const _EmptyHint(
              icon: Icons.mic_none_rounded,
              text:
                  'No recordings yet. Start the voice agent to capture intake.',
            )
          : Column(
              children: [
                for (int i = 0; i < recs.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(0xFF059669)
                                .withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.mic_rounded,
                              color: Color(0xFF059669), size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text(recs[i].filename,
                                  style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: _ink)),
                              const SizedBox(height: 3),
                              Text(
                                '${_formatDuration(recs[i].duration)} · ${_relative(recs[i].recordedAt)} · ${recs[i].s3Key}',
                                style: const TextStyle(
                                    fontSize: 11, color: _sub),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i != recs.length - 1)
                    const Divider(height: 1, color: _line),
                ],
              ],
            ),
    );
  }
}

/* =============== SHARED PANEL / HELPERS =============== */

class _Panel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  const _Panel({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Row(
              children: [
                Icon(icon, color: _brand, size: 20),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: _ink)),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 11.5, color: _sub)),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: _line),
          child,
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final IconData icon;
  final String text;
  const _EmptyHint({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Row(
        children: [
          Icon(icon, color: _sub, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text,
                style: const TextStyle(color: _sub, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

/* =============== PIPELINE PREVIEW =============== */

class _PipelinePreview extends StatelessWidget {
  const _PipelinePreview();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.account_tree_outlined, color: _brand, size: 20),
              SizedBox(width: 10),
              Text('Automation Pipeline',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _ink)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              _PipeStep(
                  n: '1',
                  title: 'Intake',
                  desc: 'Upload PDF/DOCX or capture voice input.'),
              _PipeArrow(),
              _PipeStep(
                  n: '2',
                  title: 'Encrypt',
                  desc:
                      'Objects written to S3 with SSE-KMS per patient prefix.'),
              _PipeArrow(),
              _PipeStep(
                  n: '3',
                  title: 'Structure',
                  desc:
                      'LLM maps content to Negotiated Care Plan fields.'),
              _PipeArrow(),
              _PipeStep(
                  n: '4',
                  title: 'Export',
                  desc:
                      'Review template → export signed, encrypted PDF.'),
            ],
          ),
        ],
      ),
    );
  }
}

class _PipeStep extends StatelessWidget {
  final String n, title, desc;
  const _PipeStep({required this.n, required this.title, required this.desc});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _brand.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(n,
                style: const TextStyle(
                    color: _brand,
                    fontSize: 13,
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 10),
          Text(title,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _ink)),
          const SizedBox(height: 4),
          Text(desc,
              style: const TextStyle(
                  fontSize: 11.5, color: _sub, height: 1.4)),
        ],
      ),
    );
  }
}

class _PipeArrow extends StatelessWidget {
  const _PipeArrow();
  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 6, left: 6, right: 6),
      child: Icon(Icons.arrow_forward_rounded, color: _sub, size: 18),
    );
  }
}

/* =============== FORMATTING =============== */

String _formatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

String _formatDate(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, "0")}-${d.day.toString().padLeft(2, "0")}';

String _formatDuration(Duration d) {
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  if (d.inHours > 0) return '${d.inHours}:$m:$s';
  return '$m:$s';
}

String _relative(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return '${(diff.inDays / 7).floor()}w ago';
}
