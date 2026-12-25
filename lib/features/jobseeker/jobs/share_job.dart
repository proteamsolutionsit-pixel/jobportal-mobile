/// Sharing a job: the platform's own share sheet, with or without the
/// promotional image, and copying the link.
///
/// The web offers WhatsApp, LinkedIn, Facebook, X and email buttons because a
/// browser has no share sheet of its own on a desktop. A phone does, and it
/// already lists every one of those apps that is installed — so this hands the
/// text (and optionally the picture) to the platform rather than re-drawing a
/// row of network buttons that would open web pages instead of the apps.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/environment.dart';
import '../../../core/errors/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/flood.dart';
import '../../../data/models/models.dart';

/// The public page for a job. The web app is served from the same origin as
/// the API, so this is the address a recipient opens.
String jobShareUrl(int jobId, {String base = Env.apiBaseUrl}) =>
    '${base.replaceAll(RegExp(r'/+$'), '')}/jobs/$jobId';

/// "Senior Accountant at Acme Ltd (Bengaluru)" and the link on its own line,
/// so a messaging app turns it into a preview card.
///
/// The company is left out rather than replaced with a word when the posting
/// names none — "at Confidential" reads like a company called Confidential.
String jobShareText(JobOut job, {required String url}) {
  final company = job.company?.name.trim();
  final headline = StringBuffer(job.title.trim());
  if (company != null && company.isNotEmpty) headline.write(' at $company');
  if (job.location.trim().isNotEmpty) headline.write(' (${job.location.trim()})');
  return '$headline\n$url';
}

/// The subject line where the target has one (email).
String jobShareSubject(JobOut job) {
  final company = job.company?.name.trim();
  return company == null || company.isEmpty ? job.title : '${job.title} at $company';
}

/// The share choices: the platform sheet with text, the same with the
/// picture, or copy the link.
Future<void> showShareJobSheet(BuildContext context, {required JobOut job}) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (_) => _ShareSheet(job: job),
  );
}

class _ShareSheet extends ConsumerStatefulWidget {
  const _ShareSheet({required this.job});
  final JobOut job;

  @override
  ConsumerState<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends ConsumerState<_ShareSheet> {
  bool _fetchingImage = false;

  String get _url => jobShareUrl(widget.job.id);

  Rect? _origin() {
    // iPad presents the share sheet as a popover and needs an anchor.
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Future<void> _shareText() async {
    final origin = _origin();
    Navigator.of(context).pop();
    await SharePlus.instance.share(ShareParams(
      text: jobShareText(widget.job, url: _url),
      subject: jobShareSubject(widget.job),
      sharePositionOrigin: origin,
    ));
  }

  /// The promotional PNG, held in memory and handed to the platform. It is a
  /// public image — the same bytes a crawler fetches — so a temporary copy the
  /// platform makes is fine. (A resume is never shared or cached this way.)
  Future<void> _shareImage() async {
    if (_fetchingImage) return;
    setState(() => _fetchingImage = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await ref.read(jobsRepositoryProvider).promoImage(widget.job.id);
      if (!mounted) return;
      final origin = _origin();
      Navigator.of(context).pop();
      await SharePlus.instance.share(ShareParams(
        text: jobShareText(widget.job, url: _url),
        subject: jobShareSubject(widget.job),
        files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: 'image/png')],
        fileNameOverrides: ['job-${widget.job.id}.png'],
        sharePositionOrigin: origin,
      ));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _fetchingImage = false);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.message), backgroundColor: C.bad600));
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _url));
    if (!mounted) return;
    Navigator.of(context).pop();
    showSnack(context, 'Job link copied.');
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Sp.x2, Sp.x2, Sp.x2, Sp.x3),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x3, Sp.x2, Sp.x3, Sp.x3),
              child: const Text(
                'Share this job',
                style: TextStyle(
                  fontFamily: Fonts.display,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: C.ink900,
                ),
              ),
            ),
            ListTile(
              leading: const _ShareIcon(Icons.share_rounded, FloodPill.blue),
              title: const Text('Share'),
              subtitle: const Text('WhatsApp, LinkedIn, email and more'),
              onTap: _shareText,
            ),
            ListTile(
              leading: _fetchingImage
                  ? const SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      ),
                    )
                  : const _ShareIcon(Icons.image_rounded, FloodPill.violet),
              title: const Text('Share with image'),
              subtitle: const Text('A picture of the job, with the link'),
              onTap: _fetchingImage ? null : _shareImage,
            ),
            ListTile(
              leading: const _ShareIcon(Icons.link_rounded, FloodPill.teal),
              title: const Text('Copy link'),
              onTap: _copy,
            ),
          ],
        ),
      ),
    );
  }
}

/// A pastel rounded square behind each share option's icon.
class _ShareIcon extends StatelessWidget {
  const _ShareIcon(this.icon, this.tone);
  final IconData icon;
  final ({Color bg, Color fg}) tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, size: 20, color: tone.fg),
    );
  }
}
