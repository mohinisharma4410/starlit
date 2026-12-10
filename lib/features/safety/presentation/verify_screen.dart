import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_colors.dart';
import '../application/safety_providers.dart';
import '../domain/safety_models.dart';

/// Takes a front-camera selfie. Null if cancelled. Overridden in tests.
final selfieCaptureProvider = Provider<Future<Uint8List?> Function()>((ref) {
  final demo = !ref.watch(firebaseReadyProvider);
  return () async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 1080,
        maxHeight: 1080,
        imageQuality: 85,
      );
      return file == null ? null : await file.readAsBytes();
    } catch (_) {
      // Emulators often have no camera: the demo carries on with a stand-in photo.
      if (demo) return Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xD9]);
      rethrow;
    }
  };
});

/// "Get verified": copy a random pose in a selfie; a person checks it against
/// your profile photos. The selfie is never shown on your profile.
class VerifyScreen extends ConsumerStatefulWidget {
  const VerifyScreen({super.key});

  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  VerificationRequest? _request;
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() step) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await step();
    } on SafetyFailure catch (e) {
      _error = e.message;
    } catch (_) {
      _error = "Couldn't open the camera. Check Starlit's camera permission in Settings.";
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _start() => _run(() async {
        _request = await ref.read(safetyRepositoryProvider).startVerification();
      });

  Future<void> _capture() => _run(() async {
        final request = _request!;
        final bytes = await ref.read(selfieCaptureProvider)();
        if (bytes == null) return;
        final repo = ref.read(safetyRepositoryProvider);
        await repo.uploadSelfie(request.uploadPath, bytes);
        await repo.submitVerification(request.requestId);
        _request = null;
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = ref.watch(verificationProvider).valueOrNull ?? const Verification();
    final request = _request;

    final Widget body;
    if (v.status == VerificationStatus.approved) {
      body = const _Status(
        key: Key('verify-approved'),
        icon: Icons.verified_rounded,
        title: "You're verified",
        text: 'Your badge shows on your profile and in chats, so matches know you are who your photos say.',
      );
    } else if (v.status == VerificationStatus.pending && request == null) {
      body = const _Status(
        key: Key('verify-pending'),
        icon: Icons.hourglass_top_rounded,
        title: 'Checking your selfie',
        text: "A real person compares it with your photos, usually within a few hours. We'll let you know.",
      );
    } else if (request != null) {
      body = Column(
        key: const Key('verify-pose'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Copy this pose', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(color: AppColors.blush, borderRadius: BorderRadius.circular(20)),
            child: Text(request.pose, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
          ),
          const SizedBox(height: 12),
          const Text('Face the camera in good light, no sunglasses or filters. Just you in the photo.'),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: const Key('take-selfie'),
              onPressed: _busy ? null : _capture,
              icon: const Icon(Icons.photo_camera_front_outlined),
              label: Text(_busy ? 'Sending…' : 'Take selfie'),
            ),
          ),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Status(
            icon: Icons.verified_outlined,
            title: 'Show them it’s really you',
            text: 'Take one selfie copying a pose we pick. A person on our team checks it against your photos, '
                'then a badge appears next to your name. People are more likely to say yes to a verified match.',
          ),
          if (v.status == VerificationStatus.rejected) ...[
            const SizedBox(height: 12),
            Text(
              "Last time we couldn't verify you${(v.reason ?? '').isEmpty ? '' : ': ${v.reason}'}. Try again in good light.",
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const Key('start-verify'),
              onPressed: _busy ? null : _start,
              child: const Text("Let's do it"),
            ),
          ),
          const SizedBox(height: 10),
          Text('Your selfie is only used for this check and deleted after review.', style: theme.textTheme.bodySmall),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Get verified')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          body,
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, key: const Key('verify-error'), style: TextStyle(color: theme.colorScheme.error)),
            ),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({super.key, required this.icon, required this.title, required this.text});
  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 44, color: AppColors.forest),
        const SizedBox(height: 12),
        Text(title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(text, style: theme.textTheme.bodyLarge),
      ],
    );
  }
}
