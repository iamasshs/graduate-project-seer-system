import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import 'rfid_service.dart';

/// Assign or replace a student's RFID wristband.
///
/// Flow: admin presses "بدء التسجيل" -> backend puts the bus device in
/// enrollment mode for 2 minutes -> the student taps the wristband on the
/// device -> the backend links it. This dialog listens to the student
/// document and shows success as soon as the new wristband appears.
class RfidEnrollmentDialog extends StatefulWidget {
  const RfidEnrollmentDialog({
    super.key,
    required this.studentId,
    required this.studentName,
    this.currentRfidMasked,
  });

  final String studentId;
  final String studentName;
  final String? currentRfidMasked;

  @override
  State<RfidEnrollmentDialog> createState() => _RfidEnrollmentDialogState();
}

enum _EnrollmentStage { ready, starting, waiting, success, expired }

class _RfidEnrollmentDialogState extends State<RfidEnrollmentDialog> {
  // Note: becomes a device dropdown after the devices read rule is
  // added (admin cannot read the devices collection yet).
  final _deviceController = TextEditingController(text: 'SEER-DEVICE-001');

  _EnrollmentStage _stage = _EnrollmentStage.ready;
  String? _errorMessage;
  String? _newRfidMasked;
  int _secondsLeft = 0;
  Timer? _timer;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _subscription;
  String? _initialAssignmentId;

  @override
  void dispose() {
    _timer?.cancel();
    _subscription?.cancel();
    _deviceController.dispose();
    super.dispose();
  }

  bool get _isReplacement =>
      widget.currentRfidMasked != null && widget.currentRfidMasked!.isNotEmpty;

  Future<void> _start() async {
    final deviceId = _deviceController.text.trim();

    if (!RegExp(r'^[A-Za-z0-9_-]{3,64}$').hasMatch(deviceId)) {
      setState(() => _errorMessage = 'أدخل معرّف جهاز صالحًا');
      return;
    }

    setState(() {
      _stage = _EnrollmentStage.starting;
      _errorMessage = null;
    });

    try {
      final studentRef = FirebaseFirestore.instance
          .collection('students')
          .doc(widget.studentId);
      final before = await studentRef.get();
      _initialAssignmentId = before.data()?['rfidAssignmentId']?.toString();

      final seconds = await RfidService.startEnrollment(
        studentId: widget.studentId,
        deviceId: deviceId,
      );

      if (!mounted) return;

      setState(() {
        _stage = _EnrollmentStage.waiting;
        _secondsLeft = seconds;
      });

      _subscription = studentRef.snapshots().listen(_onStudentChanged);
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_secondsLeft <= 1) {
          _timer?.cancel();
          _subscription?.cancel();
          setState(() {
            _secondsLeft = 0;
            if (_stage == _EnrollmentStage.waiting) {
              _stage = _EnrollmentStage.expired;
            }
          });
        } else {
          setState(() => _secondsLeft--);
        }
      });
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = _EnrollmentStage.ready;
        _errorMessage = switch (error.code) {
          'not-found' => 'الطالب أو الجهاز غير موجود، أو الجهاز غير مفعّل',
          'permission-denied' => 'ليست لديك صلاحية تسجيل الأساور',
          'unauthenticated' => 'يرجى تسجيل الدخول مرة أخرى',
          'invalid-argument' => 'بيانات الطالب أو الجهاز غير صالحة',
          _ => 'تعذر بدء التسجيل. حاول مرة أخرى',
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _EnrollmentStage.ready;
        _errorMessage = 'حدث خطأ غير متوقع';
      });
    }
  }

  void _onStudentChanged(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data();
    final assignmentId = data?['rfidAssignmentId']?.toString();

    if (assignmentId != null &&
        assignmentId.isNotEmpty &&
        assignmentId != _initialAssignmentId &&
        mounted) {
      _timer?.cancel();
      _subscription?.cancel();
      setState(() {
        _stage = _EnrollmentStage.success;
        _newRfidMasked = data?['rfidMasked']?.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AuthColors.border),
        ),
        title: Text(
          _isReplacement ? 'استبدال سوار RFID' : 'تعيين سوار RFID',
          style: const TextStyle(
            color: AuthColors.ink,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(width: 440, child: _buildContent()),
        actions: _buildActions(),
      ),
    );
  }

  Widget _buildContent() {
    final studentLine = Text(
      'الطالب: ${widget.studentName}'
      '${_isReplacement ? '\nالسوار الحالي: ${widget.currentRfidMasked}' : ''}',
      style: const TextStyle(color: AuthColors.ink, height: 1.6),
    );

    switch (_stage) {
      case _EnrollmentStage.ready:
      case _EnrollmentStage.starting:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            studentLine,
            const SizedBox(height: 16),
            TextField(
              controller: _deviceController,
              enabled: _stage == _EnrollmentStage.ready,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: 'معرّف جهاز الحافلة',
                filled: true,
                fillColor: AuthColors.page,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AuthColors.border),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              _isReplacement
                  ? 'بعد الضغط على "بدء التسجيل" يمرّر الطالب السوار الجديد '
                        'على جهاز الحافلة، وسيُعطَّل السوار القديم تلقائيًا.'
                  : 'بعد الضغط على "بدء التسجيل" يمرّر الطالب السوار على '
                        'جهاز الحافلة خلال دقيقتين.',
              style: const TextStyle(
                color: AuthColors.secondary,
                fontSize: 13,
                height: 1.6,
              ),
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                style: const TextStyle(color: AuthColors.error),
              ),
            ],
          ],
        );
      case _EnrollmentStage.waiting:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            studentLine,
            const SizedBox(height: 20),
            const Icon(Icons.nfc_rounded, size: 56, color: AuthColors.blue),
            const SizedBox(height: 12),
            const Text(
              'اطلب من الطالب تمرير السوار على جهاز الحافلة الآن',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AuthColors.ink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'الوقت المتبقي: $_secondsLeft ثانية',
              style: const TextStyle(color: AuthColors.secondary),
            ),
            const SizedBox(height: 12),
            const LinearProgressIndicator(
              color: AuthColors.blue,
              backgroundColor: AuthColors.border,
            ),
          ],
        );
      case _EnrollmentStage.success:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.check_circle_rounded,
              size: 56,
              color: AuthColors.green,
            ),
            const SizedBox(height: 12),
            Text(
              'تم تعيين السوار ${_newRfidMasked ?? ''} '
              'للطالب ${widget.studentName}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AuthColors.green,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        );
      case _EnrollmentStage.expired:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.timer_off_outlined,
              size: 56,
              color: AuthColors.error,
            ),
            const SizedBox(height: 12),
            const Text(
              'انتهت مهلة التسجيل دون تمرير سوار. يمكنك المحاولة مرة أخرى.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AuthColors.ink, height: 1.6),
            ),
          ],
        );
    }
  }

  List<Widget> _buildActions() {
    switch (_stage) {
      case _EnrollmentStage.ready:
      case _EnrollmentStage.starting:
        return [
          TextButton(
            onPressed: _stage == _EnrollmentStage.starting
                ? null
                : () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _stage == _EnrollmentStage.starting ? null : _start,
            style: FilledButton.styleFrom(backgroundColor: AuthColors.blue),
            child: _stage == _EnrollmentStage.starting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('بدء التسجيل'),
          ),
        ];
      case _EnrollmentStage.waiting:
        return [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ];
      case _EnrollmentStage.success:
        return [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(backgroundColor: AuthColors.green),
            child: const Text('تم'),
          ),
        ];
      case _EnrollmentStage.expired:
        return [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
          FilledButton(
            onPressed: () => setState(() => _stage = _EnrollmentStage.ready),
            style: FilledButton.styleFrom(backgroundColor: AuthColors.blue),
            child: const Text('المحاولة مرة أخرى'),
          ),
        ];
    }
  }
}
