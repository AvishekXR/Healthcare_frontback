import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/patient.dart';
import '../services/s3_service.dart';

const _border = Color(0xFF1E293B);
const _headerFill = Color(0xFFE2E8F0);
const _labelColor = Color(0xFF0F172A);

class CarePlanTemplateScreen extends StatefulWidget {
  final Patient patient;
  const CarePlanTemplateScreen({super.key, required this.patient});

  @override
  State<CarePlanTemplateScreen> createState() =>
      _CarePlanTemplateScreenState();
}

class _CarePlanTemplateScreenState extends State<CarePlanTemplateScreen> {
  bool _exporting = false;

  Future<void> _downloadPdf() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    // TODO: replace with the real PDF bytes when the export pipeline is wired
    // (e.g. printing/pdf packages or a server-side render). For now we send
    // an empty placeholder so the upload path is exercised end-to-end.
    final bytes = Uint8List(0);
    final key = await S3Service.instance.uploadCarePlanPdf(
      patientId: widget.patient.id,
      filename:
          'care-plan-${widget.patient.lastName.toLowerCase()}-${DateTime.now().millisecondsSinceEpoch}.pdf',
      bytes: bytes,
    );
    if (!mounted) return;
    setState(() => _exporting = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFF0F766E),
        content: Text('Encrypted PDF queued → s3://…/$key'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The document is a long list of sections — building it eagerly caused
    // a visible lag when opening the screen. Wrap it in a ListView.builder
    // so only on-screen sections are built on each frame.
    final p = widget.patient;
    final sections = _buildSections(p);
    return Scaffold(
      backgroundColor: const Color(0xFFEEF1F6),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0.5,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Negotiated Care Plan',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
            ),
            Text(
              '${p.fullName} · ACES ${p.aces}',
              style: const TextStyle(
                  fontSize: 11, color: Color(0xFF64748B), height: 1.2),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: ElevatedButton.icon(
              onPressed: _exporting ? null : _downloadPdf,
              icon: _exporting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.picture_as_pdf_rounded, size: 18),
              label: Text(_exporting ? 'Exporting…' : 'Download PDF'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF7C3AED),
                foregroundColor: Colors.white,
                disabledBackgroundColor:
                    const Color(0xFF7C3AED).withValues(alpha: 0.6),
                disabledForegroundColor: Colors.white,
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 980),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ListView.builder(
              padding: const EdgeInsets.all(32),
              itemCount: sections.length,
              addAutomaticKeepAlives: false,
              addRepaintBoundaries: true,
              itemBuilder: (_, i) => sections[i],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildSections(Patient p) {
    return [
      _DocHeader(patient: p),
      const SizedBox(height: 14),
      const _TopInfoBlock(),
      const _MedicalStatusBlock(),
      const _SpecialtyNeedsBlock(),
      const _EvacuationBlock(),
      const _SpecialInstructionsBlock(),
      const SizedBox(height: 18),
      const _CareHeader(),
      const _CommunicationSection(),
      const _MedicationManagementSection(),
      const _CareHeader(),
      const _AdministrationSection(),
      const _TreatmentsSection(),
      const _HealthMonitorSection(),
      const _NursingSection(),
      const _CareHeader(),
      const _PsychSocialSection(),
      const _UniversalPrecautionsSection(),
      const _CareHeader(),
      const _MobilitySection(),
      const _BedMobilitySection(),
      const _EatingSection(),
      const _CareHeader(),
      const _ToiletingSection(),
      const _DressingSection(),
      const _PersonalHygieneSection(),
      const _BathingSection(),
      const _CareHeader(),
      const _BodyCareSection(),
      const _ManagingFinancesSection(),
      const _ShoppingSection(),
      const _TransportationSection(),
      const _ActivitiesSection(),
      const _SmokingSection(),
      const _CaseManagementSection(),
      const _OtherIssuesSection(),
      const SizedBox(height: 24),
      const _WacInstructions(),
      const SizedBox(height: 14),
      const _SignatureBlock(),
      const SizedBox(height: 14),
      const _VerbalAgreementFooter(),
    ];
  }
}

class _DocHeader extends StatelessWidget {
  final Patient patient;
  const _DocHeader({required this.patient});
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          'NEGOTIATED CARE PLAN',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
            color: _labelColor,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${patient.fullName}  ·  ACES ${patient.aces}  ·  Age ${patient.ageYears}  ·  ${patient.primaryLanguage}',
          textAlign: TextAlign.center,
          style: const TextStyle(
              fontSize: 11.5,
              color: Color(0xFF475569),
              letterSpacing: 0.4,
              fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/* ====================== TOP INFO BLOCK ====================== */

class _TopInfoBlock extends StatelessWidget {
  const _TopInfoBlock();

  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      children: [
        // Row 1
        _TRow([
          _HCell('RESIDENT NAME', flex: 2),
          _HCell('PROVIDER NAME', flex: 3),
        ]),
        _TRow([_FillCell(flex: 2), _FillCell(flex: 3)]),
        // Row 2
        _TRow([
          _HCell('CURRENT DATE', flex: 2),
          _HCell('DATE ENTERED', flex: 2),
          _HCell('DATE DISCHARGED', flex: 1),
        ]),
        _TRow([_FillCell(flex: 2), _FillCell(flex: 2), _FillCell(flex: 1)]),
        // Row 3
        _TRow([
          _HCell('DATE OF BIRTH'),
          _HCell('AGE'),
          _HCell('SSN'),
          _HCell('PRIMARY LANGUAGE'),
        ]),
        _TRow([_FillCell(), _FillCell(), _FillCell(), _FillCell()]),
        // Interested Party
        _TRow([
          _HCell('NAME & ADDRESS OF INTERESTED PARTY (GUARDIAN, POA, FAMILY)',
              flex: 3),
          _HCell('HOME PHONE', flex: 2),
        ]),
        _TRow([_FillCell(flex: 3, minHeight: 48), _FillCell(flex: 2)]),
        // Case Manager
        _TRow([
          _HCell('NAME OF CASE MANAGER:', flex: 3),
          _HCell('WORK PHONE', flex: 2),
        ]),
        _TRow([_FillCell(flex: 3), _FillCell(flex: 2)]),
        // Physician
        _TRow([
          _HCell('NAME OF PHYSICIAN OR MEDICAL GROUP', flex: 3),
          _HCell('PHONE', flex: 1),
          _HCell('FAX', flex: 1),
        ]),
        _TRow([_FillCell(flex: 3), _FillCell(flex: 1), _FillCell(flex: 1)]),
        // Pharmacy
        _TRow([
          _HCell('PHARMACY NAME', flex: 3),
          _HCell('PHONE', flex: 1),
          _HCell('FAX', flex: 1),
        ]),
        _TRow([_FillCell(flex: 3), _FillCell(flex: 1), _FillCell(flex: 1)]),
        // Dentist
        _TRow([
          _HCell('NAME OF DENTIST OR DENTAL GROUP', flex: 3),
          _HCell('PHONE', flex: 1),
          _HCell('FAX', flex: 1),
        ]),
        _TRow([_FillCell(flex: 3), _FillCell(flex: 1), _FillCell(flex: 1)]),
        // Advance Directive
        _TRow([
          _HCell('ADVANCE DIRECTIVE', flex: 2),
          _HCell('YES'),
          _HCell('NO'),
          _HCell('IF YES, SPECIFY TYPE(S)', flex: 3),
        ]),
        _TRow([
          _FillCell(flex: 2),
          _CheckCell(),
          _CheckCell(),
          _FillCell(flex: 3),
        ]),
        // Legal Documents
        _TRow([
          _HCell('LEGAL DOCUMENTS', flex: 2),
          _HCell('YES'),
          _HCell('NO'),
          _HCell('IF YES, SPECIFY TYPE(S)', flex: 3),
        ]),
        _TRow([
          _FillCell(flex: 2),
          _CheckCell(),
          _CheckCell(),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== MEDICAL STATUS ====================== */

class _MedicalStatusBlock extends StatelessWidget {
  const _MedicalStatusBlock();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([_HCell('CURRENT MEDICAL STATUS:', flex: 1)]),
        _TRow([_FillCell(minHeight: 72)]),
        _TRow([_HCell('MEDICAL HISTORY:', flex: 1)]),
        _TRow([_FillCell(minHeight: 56)]),
      ],
    );
  }
}

/* ====================== SPECIALTY NEEDS ====================== */

class _SpecialtyNeedsBlock extends StatelessWidget {
  const _SpecialtyNeedsBlock();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          const _HCell('', flex: 3),
          _HCell('YES'),
          _HCell('NO'),
          _HCell('COMMENTS', flex: 4),
        ]),
        for (final item in const [
          'SPECIALTY NEEDS',
          'DEMENTIA',
          'MENTAL HEALTH',
          'DEVELOPMENTAL DISABILITY',
        ])
          _TRow([
            _HCell(item, flex: 3),
            _CheckCell(),
            _CheckCell(),
            _FillCell(flex: 4),
          ]),
      ],
    );
  }
}

/* ====================== EMERGENCY EVACUATION ====================== */

class _EvacuationBlock extends StatelessWidget {
  const _EvacuationBlock();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('EMERGENCY EVACUATION', flex: 5),
          _HCell('YES'),
          _HCell('NO'),
        ]),
        _TRow([
          _HCell('INDEPENDENT', flex: 1),
          _ParaCell(
            'Resident is Physically & mentally capable of safely getting out of the home without the assistance of another individual or the use of mobility aids.  (The resident is considered independent if capable of getting out after one verbal cue)',
            flex: 4,
          ),
          _CheckCell(),
          _CheckCell(),
        ]),
        _TRow([
          _HCell('ASSISTANCE REQUIRED', flex: 1),
          _ParaCell(
            'Resident Is not physically or mentally capable of getting out of the house without assistance from another individual or mobility aids.',
            flex: 4,
          ),
          _CheckCell(),
          _CheckCell(),
        ]),
      ],
    );
  }
}

/* ====================== SPECIAL INSTRUCTIONS ====================== */

class _SpecialInstructionsBlock extends StatelessWidget {
  const _SpecialInstructionsBlock();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([_HCell('SPECIAL INSTRUCTIONS:', flex: 1)]),
        _TRow([_FillCell(minHeight: 64)]),
      ],
    );
  }
}

/* ====================== CARE HEADER ROW ====================== */

class _CareHeader extends StatelessWidget {
  const _CareHeader();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: true,
      children: [
        _TRow([
          _HCell('CARE AND SERVICES', flex: 4, emphasized: true),
          _HCell('RESIDENT STRENGTHS/WHAT RESIDENT PREFERS TO DO INDEPENDENTLY',
              flex: 3, emphasized: true),
          _HCell('WHAT PROVIDER/CAREGIVER/SUPPORT PERSON DOES/WHEN & HOW',
              flex: 3, emphasized: true),
        ]),
      ],
    );
  }
}

/* ====================== COMMUNICATION ====================== */

class _CommunicationSection extends StatelessWidget {
  const _CommunicationSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('COMMUNICATION:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _SplitHeader('SPEECH/HEARING/VISION', ['Yes', 'No']),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        for (final item in const [
          'Problems with speech',
          'Describe:',
          'Hearing problems',
          'Describe/aid:',
          'Visual problems',
          'Describe/aid:',
        ])
          _TRow([
            _SubRowHeader(item),
            _FillCell(flex: 3),
            _FillCell(flex: 3),
          ]),
        _TRow([
          _HCell('Telephone Use', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Language:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Describe', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== MEDICATION MANAGEMENT ====================== */

class _MedicationManagementSection extends StatelessWidget {
  const _MedicationManagementSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('MEDICATION MANAGEMENT:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _HCell('Self Administration  (Check all that apply)', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _MedGridCell(const [
            ['Oral', 'Sprays'],
            ['Topical', 'Injections'],
            ['Eye drops/ointments', 'Allergy Kits'],
            ['Inhalers', 'Keep Own Meds'],
          ], flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _HCell('SELF MEDICATION W/ASSISTANCE', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _MedGridCell(const [
            ['Oral', 'Sprays'],
            ['Topical', 'Allergy Kits'],
            ['Eye drops/ointments', 'Meds Organizer'],
            ['Inhalers', 'Equipment:'],
          ], flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== ADMINISTRATION ====================== */

class _AdministrationSection extends StatelessWidget {
  const _AdministrationSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('ADMINISTRATION', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _CheckTripleCell('Nurse Delegated?', 'Yes', 'No', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _MedGridCell(const [
            ['Oral', 'Sprays'],
            ['Topical', 'Allergy Kits'],
            ['Eye drops/ointments', 'Meds Organizer'],
            ['Oxygen use', 'Equipment:'],
          ], flex: 4),
          _FillCell(flex: 3, minHeight: 120),
          _FillCell(flex: 3, minHeight: 120),
        ]),
        _TRow([
          _InjectionRow(flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _HCell('Medication plans when resident not in home:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _FillCell(flex: 4, minHeight: 72),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

class _InjectionRow extends StatelessWidget {
  final int flex;
  const _InjectionRow({required this.flex});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: const [
            Text('Injections',
                style: TextStyle(
                    fontSize: 11.5, fontWeight: FontWeight.w600)),
            SizedBox(width: 12),
            _CheckBox(),
            SizedBox(width: 4),
            Text('Yes', style: TextStyle(fontSize: 11.5)),
            SizedBox(width: 10),
            _CheckBox(),
            SizedBox(width: 4),
            Text('No', style: TextStyle(fontSize: 11.5)),
          ]),
          const SizedBox(height: 4),
          const Text('If yes:', style: TextStyle(fontSize: 11.5)),
          Row(children: const [_CheckBox(), SizedBox(width: 5), Text('Surrogate', style: TextStyle(fontSize: 11.5))]),
          Row(children: const [_CheckBox(), SizedBox(width: 5), Text('By family', style: TextStyle(fontSize: 11.5))]),
          Row(children: const [_CheckBox(), SizedBox(width: 5), Text('Licensed professional', style: TextStyle(fontSize: 11.5))]),
        ],
      ),
    );
  }
}

/* ====================== TREATMENTS ====================== */

class _TreatmentsSection extends StatelessWidget {
  const _TreatmentsSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('TREATMENT/PROGRAMS/THERAPIES', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 110),
        ]),
      ],
    );
  }
}

/* ====================== HEALTH MONITOR ====================== */

class _HealthMonitorSection extends StatelessWidget {
  const _HealthMonitorSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _SplitHeader('Health issues to monitor:', ['Yes', 'No']),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        for (final it in const ['Oxygen Use', 'Pain', 'Weight Loss/Gain'])
          _TRow([
            _YesNoRow(it),
            _FillCell(flex: 3),
            _FillCell(flex: 3),
          ]),
        _TRow([
          _HCell('Programs the resident attends, such as adult day health',
              flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _FillCell(flex: 4, minHeight: 48),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== NURSING ====================== */

class _NursingSection extends StatelessWidget {
  const _NursingSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _SplitHeader('Nursing Consultation/Treatments', ['Yes', 'No']),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('RN Delegation'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('What tasks:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Consent'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Physical Enablers:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== PSYCH / SOCIAL ====================== */

class _PsychSocialSection extends StatelessWidget {
  const _PsychSocialSection();
  @override
  Widget build(BuildContext context) {
    const behaviorList = [
      'Sleep disturbance',
      'Memory impairment (Short-term)',
      'Memory impairment (Long-term)',
      'Decision making',
      'Disruptive behavior',
      'Assaultive',
      'Resistive',
      'Depression',
      'Anxiety',
      'Disorientation',
      'Wandering in home',
      'Exit seeking',
      'Hallucinations',
      'Delusions',
    ];
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _SplitHeader('PSYCH/SOCIAL/COGNITIVE STATUS', ['Yes', 'No']),
          _ParaCell(
              'What resident does\nDescribe behaviors - be specific: easily irritable/agitated requiring intervention, Extreme/rapid mood swings, Hallucinations, In appropriate toileting/menses, in appropriate verbal noises casing distress to others; intentional self-injuries; resistive to care with worlds/gestures, sexual acting out',
              flex: 3,
              minHeight: 180),
          _ParaCell(
              'Describe specific non-medication (behavioral/environmental) interventions to address the symptoms:',
              flex: 3,
              minHeight: 180),
        ]),
        for (final it in behaviorList)
          _TRow([
            _YesNoRow(it),
            _FillCell(flex: 3),
            _FillCell(flex: 3),
          ]),
        _TRow([
          _LabeledFill('If yes, describe:', flex: 4, minHeight: 48),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Requires psychopharmacological medications'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('If yes, describe symptoms for each medication:',
              flex: 4, minHeight: 96),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== UNIVERSAL PRECAUTIONS ====================== */

class _UniversalPrecautionsSection extends StatelessWidget {
  const _UniversalPrecautionsSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('UNIVERSAL PRECAUTIONS', flex: 4),
          _FillCell(flex: 3),
          _ParaCell(
            'Caregiver will use latex/plastic gloves when in contact with any secretions to prevent spread of infection.  Thorough hand washing with soap will be done before and after gloving.  Gloves will be put on and discarded at the end of each task.',
            flex: 3,
            minHeight: 110,
          ),
        ]),
      ],
    );
  }
}

/* ====================== MOBILITY ====================== */

class _MobilitySection extends StatelessWidget {
  const _MobilitySection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('MOBILITY', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _HCell('In room & immediate living environment:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _HCell('Outside of immediate living environment (to include outdoors):',
              flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Equipment:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences/Choices:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== BED MOBILITY / TRANSFER ====================== */

class _BedMobilitySection extends StatelessWidget {
  const _BedMobilitySection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('BED MOBILITY/TRANSFER', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 140),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Skin care due to inability to position self:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Equipment/supplies:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Risk for falls:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Enablers:', flex: 4, minHeight: 56),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill(
              'Safety assessment, alternatives explored; how to keep resident safe:',
              flex: 4,
              minHeight: 72),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Night time care needs:', flex: 4, minHeight: 72),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== EATING ====================== */

class _EatingSection extends StatelessWidget {
  const _EatingSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('EATING', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 160),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Special diet/supplements:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Eating habits:', flex: 4, minHeight: 48),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Food allergies', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences/equipment', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== TOILETING ====================== */

class _ToiletingSection extends StatelessWidget {
  const _ToiletingSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('TOILETING/CONTINENCE ISSUES', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Bladder incontinence'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _HCell('Occasional', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Bowel incontinence'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _HCell('Occasional', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Skin cares due to bowel/bladder incontinence:',
              flex: 4, minHeight: 48),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Equipment:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== DRESSING ====================== */

class _DressingSection extends StatelessWidget {
  const _DressingSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('DRESSING', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 100),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Equipment:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== PERSONAL HYGIENE ====================== */

class _PersonalHygieneSection extends StatelessWidget {
  const _PersonalHygieneSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('PERSONAL HYGIENE', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 120),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Oral hygiene, including dentures:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('When and how often:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== BATHING ====================== */

class _BathingSection extends StatelessWidget {
  const _BathingSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('BATHING', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 120),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('How often:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('When:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Equipment:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== BODY CARE ====================== */

class _BodyCareSection extends StatelessWidget {
  const _BodyCareSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell(
              'BODY CARE (Foot care, skin care, nail care, range of motion, dressing changes)',
              flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 140),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Foot care:'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Skin care:'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('How often:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Skin problems:'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Describe:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Dressing changes:'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _YesNoRow('Nurse delegated:'),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== MANAGING FINANCES ====================== */

class _ManagingFinancesSection extends StatelessWidget {
  const _ManagingFinancesSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('MANAGING FINANCES', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 80),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Who manages finances:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Financial records:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== SHOPPING ====================== */

class _ShoppingSection extends StatelessWidget {
  const _ShoppingSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('SHOPPING', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 80),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Special transportation needs:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('How often:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== TRANSPORTATION ====================== */

class _TransportationSection extends StatelessWidget {
  const _TransportationSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('TRANSPORTATION', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 80),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Medical services:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Special transportation needs:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Equipment:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('How often:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== ACTIVITIES ====================== */

class _ActivitiesSection extends StatelessWidget {
  const _ActivitiesSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('ACTIVITIES/SOCIAL NEEDS', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3, minHeight: 180),
        ]),
        _TRow([
          _CheckTripleCell('Independent', 'Assistance', 'Dependent', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Interests/Activities/Religious Activities:',
              flex: 4, minHeight: 48),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Social/Cultural Traditions/Preferences:',
              flex: 4, minHeight: 48),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Family/Friends/Relationships:', flex: 4, minHeight: 48),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Employment Support:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Clubs/Groups/Day Health:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Emergency Numbers Provided:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Special Arrangements:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Participation Issues:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== SMOKING ====================== */

class _SmokingSection extends StatelessWidget {
  const _SmokingSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('SMOKING', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _CheckTripleCell('Yes', 'No', '', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Safety Concerns:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
        _TRow([
          _LabeledFill('Preferences:', flex: 4),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== CASE MANAGEMENT ====================== */

class _CaseManagementSection extends StatelessWidget {
  const _CaseManagementSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('CASE MANAGEMENT', flex: 4),
          _FillCell(flex: 3),
          _ParaCell(
            'Contact the case manager when:\nThe resident needs assistive device or other services to meet the needs\n\nWhen you need help with the care plan\nSignificant changes with the condition/needs that necessitate changes with the care plan',
            flex: 3,
            minHeight: 140,
          ),
        ]),
        _TRow([
          _FillCell(flex: 4, minHeight: 40),
          _FillCell(flex: 3),
          _FillCell(flex: 3),
        ]),
      ],
    );
  }
}

/* ====================== OTHER ISSUES ====================== */

class _OtherIssuesSection extends StatelessWidget {
  const _OtherIssuesSection();
  @override
  Widget build(BuildContext context) {
    return _FramedTable(
      topBorder: false,
      children: [
        _TRow([
          _HCell('OTHER ISSUES/CONCERNS/PROBLEMS', flex: 4),
          _FillCell(flex: 3, minHeight: 120),
          _FillCell(flex: 3, minHeight: 120),
        ]),
      ],
    );
  }
}

/* ====================== WAC INSTRUCTIONS ====================== */

class _WacInstructions extends StatelessWidget {
  const _WacInstructions();
  @override
  Widget build(BuildContext context) {
    const items = [
      'Developed within 30 days of admission based on the Assessment and the Preliminary Service Plan.',
      'Describes/identifies: (a) The services to be provided; (b) Who will provide the services; and (c) When and How the services will be provided.',
      "Designed to meet the Resident's Needs, Preferences, and Choices.",
      "Developed with input from the Resident and/or the Resident's Representative / Surrogate Decision Maker, appropriate professionals, and the case manager, if applicable",
      "Agreed to, Signed and Dated by the Resident and/or the Resident's Representative / Surrogate Decision Maker, appropriate professionals, and the provider.",
      'The signed copy of the plan must be given to the Case Manager if Resident is receiving services paid for fully or partially by the department.',
      "Reviewed and Revised: (a) at least every 12 months; (b) upon any significant change in Resident's physical or mental condition; and (c) upon",
      'Resident request.',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'WAC 388-76-615 Negotiated Care Plan. Brief instructions based on WAC',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 6),
        for (int i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 28,
                  child: Text('${i + 1})',
                      style: const TextStyle(fontSize: 12, height: 1.4)),
                ),
                Expanded(
                  child: Text(
                    items[i],
                    style: const TextStyle(fontSize: 12, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/* ====================== SIGNATURE BLOCK ====================== */

class _SignatureBlock extends StatelessWidget {
  const _SignatureBlock();
  @override
  Widget build(BuildContext context) {
    const roles = [
      'PROVIDER',
      'RESIDENT',
      'RESIDENT REPRESENTATIVE',
      'RESIDENT REPRESENTATIVE',
      'SURROGATE DECISION MAKER',
      'CASE MANAGER',
      'SOCIAL WORKER',
      'HEALTH PROFESSIONAL',
      'OTHER:',
      'OTHER:',
    ];
    return _FramedTable(
      children: [
        _TRow([_HCell('DATE OF ORIGINAL PLAN:', flex: 1)]),
        _TRow([_FillCell(minHeight: 28)]),
        _TRow([
          _HCell('TITLE/TYPE', flex: 3),
          _HCell('SIGNATURE', flex: 4),
          _HCell('DATE', flex: 2),
          _HCell('REVIEW/REVISE DATE', flex: 3),
          _HCell('REVIEW/REVISE DATE', flex: 3),
        ]),
        for (final r in roles)
          _TRow([
            _HCell(r, flex: 3),
            _FillCell(flex: 4, minHeight: 28),
            _FillCell(flex: 2),
            _FillCell(flex: 3),
            _FillCell(flex: 3),
          ]),
      ],
    );
  }
}

/* ====================== FOOTER ====================== */

class _VerbalAgreementFooter extends StatelessWidget {
  const _VerbalAgreementFooter();
  @override
  Widget build(BuildContext context) {
    return const Text(
      'The person signing writes the date s/he actually read and agreed to the plan.  If the participant has verbally agreed to the plan, the provider should note below:  (a) the name and role of the participant; (b) the date the participant had the plan to read to them; and (c) what if any changes the participant recommended for the plan.',
      style: TextStyle(fontSize: 12, height: 1.5),
    );
  }
}

/* ======================================================================
   SHARED BUILDING BLOCKS — frame, rows, cells
   ====================================================================== */

class _FramedTable extends StatelessWidget {
  final List<_TRow> children;
  final bool topBorder;
  const _FramedTable({required this.children, this.topBorder = true});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
              color: topBorder ? _border : Colors.transparent, width: 1),
          left: const BorderSide(color: _border, width: 1),
          right: const BorderSide(color: _border, width: 1),
          bottom: const BorderSide(color: _border, width: 1),
        ),
      ),
      child: Column(children: children),
    );
  }
}

class _TRow extends StatelessWidget {
  final List<Widget> cells;
  const _TRow(this.cells);

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (int i = 0; i < cells.length; i++) _wrap(cells[i], i),
        ],
      ),
    );
  }

  Widget _wrap(Widget child, int i) {
    final flex = child is _Cell ? child.flex : 1;
    return Expanded(
      flex: flex,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: i == cells.length - 1 ? Colors.transparent : _border,
              width: 1,
            ),
            bottom: const BorderSide(color: _border, width: 1),
          ),
        ),
        child: child,
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  final int flex;
  final double minHeight;
  final Color? background;
  final Widget child;
  const _Cell({
    this.flex = 1,
    this.minHeight = 24,
    this.background,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: child,
    );
  }
}

class _HCell extends StatelessWidget {
  final String text;
  final int flex;
  final bool emphasized;
  const _HCell(this.text, {this.flex = 1, this.emphasized = false});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      background: _headerFill,
      minHeight: 28,
      child: Text(
        text,
        style: TextStyle(
          fontSize: emphasized ? 11.5 : 11,
          fontWeight: FontWeight.w700,
          color: _labelColor,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _FillCell extends StatelessWidget {
  final int flex;
  final double minHeight;
  const _FillCell({this.flex = 1, this.minHeight = 30});
  @override
  Widget build(BuildContext context) {
    final multiline = minHeight > 40;
    return _Cell(
      flex: flex,
      minHeight: minHeight,
      child: TextField(
        maxLines: multiline ? null : 1,
        minLines: multiline ? null : 1,
        expands: multiline,
        textAlignVertical: TextAlignVertical.top,
        style: const TextStyle(fontSize: 12, color: _labelColor),
        decoration: const InputDecoration(
          isCollapsed: true,
          border: InputBorder.none,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

class _CheckCell extends StatelessWidget {
  final int flex;
  const _CheckCell({this.flex = 1});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      minHeight: 30,
      child: const Center(child: _CheckBox()),
    );
  }
}

class _CheckBox extends StatefulWidget {
  final double size;
  const _CheckBox({this.size = 14});
  @override
  State<_CheckBox> createState() => _CheckBoxState();
}

class _CheckBoxState extends State<_CheckBox> {
  bool _on = false;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => setState(() => _on = !_on),
      borderRadius: BorderRadius.circular(2),
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: _on ? const Color(0xFF0F766E) : Colors.white,
          border: Border.all(
              color: const Color(0xFF475569), width: 1),
          borderRadius: BorderRadius.circular(2),
        ),
        child: _on
            ? const Icon(Icons.check, size: 11, color: Colors.white)
            : null,
      ),
    );
  }
}

class _ParaCell extends StatelessWidget {
  final String text;
  final int flex;
  final double minHeight;
  const _ParaCell(this.text, {this.flex = 1, this.minHeight = 24});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      minHeight: minHeight,
      child: Text(
        text,
        style: const TextStyle(fontSize: 11.5, height: 1.4),
      ),
    );
  }
}

class _SubRowHeader extends StatelessWidget {
  final String text;
  final int flex;
  const _SubRowHeader(this.text, {this.flex = 4});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      minHeight: 28,
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
          ),
          const SizedBox(width: 40, child: Center(child: _CheckBox())),
          const SizedBox(width: 40, child: Center(child: _CheckBox())),
        ],
      ),
    );
  }
}

class _SplitHeader extends StatelessWidget {
  final String text;
  final List<String> cols;
  final int flex;
  const _SplitHeader(this.text, this.cols, {this.flex = 4});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      background: _headerFill,
      minHeight: 28,
      child: Row(
        children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700)),
          ),
          for (final c in cols)
            SizedBox(
              width: 40,
              child: Center(
                child: Text(c,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
    );
  }
}

class _CheckTripleCell extends StatelessWidget {
  final String a, b, c;
  final int flex;
  const _CheckTripleCell(this.a, this.b, this.c, {this.flex = 4});
  @override
  Widget build(BuildContext context) {
    final labels = [a, b, c].where((x) => x.isNotEmpty).toList();
    return _Cell(
      flex: flex,
      minHeight: 28,
      child: Wrap(
        spacing: 14,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final l in labels)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const _CheckBox(),
                const SizedBox(width: 5),
                Text(l, style: const TextStyle(fontSize: 11.5)),
              ],
            ),
        ],
      ),
    );
  }
}

class _YesNoRow extends StatelessWidget {
  final String text;
  final int flex;
  const _YesNoRow(this.text, {this.flex = 4});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      minHeight: 26,
      child: Row(
        children: [
          Expanded(
              child: Text(text, style: const TextStyle(fontSize: 11.5))),
          const SizedBox(width: 40, child: Center(child: _CheckBox())),
          const SizedBox(width: 40, child: Center(child: _CheckBox())),
        ],
      ),
    );
  }
}

class _LabeledFill extends StatelessWidget {
  final String label;
  final int flex;
  final double minHeight;
  const _LabeledFill(this.label, {this.flex = 4, this.minHeight = 30});
  @override
  Widget build(BuildContext context) {
    final multiline = minHeight > 40;
    return _Cell(
      flex: flex,
      minHeight: minHeight,
      child: multiline
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                Expanded(
                  child: TextField(
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(fontSize: 12),
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w600)),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    style: const TextStyle(fontSize: 12),
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MedGridCell extends StatelessWidget {
  final List<List<String>> rows;
  final int flex;
  const _MedGridCell(this.rows, {this.flex = 4});
  @override
  Widget build(BuildContext context) {
    return _Cell(
      flex: flex,
      minHeight: rows.length * 20.0 + 16,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in rows)
            SizedBox(
              height: 18,
              child: Row(
                children: [
                  Expanded(child: _checkLine(r[0])),
                  Expanded(child: _checkLine(r.length > 1 ? r[1] : '')),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _checkLine(String label) {
    if (label.isEmpty) return const SizedBox();
    return Row(
      children: [
        const _CheckBox(),
        const SizedBox(width: 5),
        Expanded(
          child: Text(label, style: const TextStyle(fontSize: 11.5)),
        ),
      ],
    );
  }
}
