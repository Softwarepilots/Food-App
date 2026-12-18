import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// View (new tab) and Download buttons for an uploaded file's signed links. Without links it says
/// so and leaves [actions] out, so nobody decides on a file they can't open.
class FileLinkButtons extends StatelessWidget {
  final String? fileUrl;
  final String? downloadUrl;
  final List<Widget> actions;

  const FileLinkButtons({super.key, required this.fileUrl, required this.downloadUrl, this.actions = const []});

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } on Exception {
      opened = false;
    }
    if (!opened) {
      messenger.showSnackBar(const SnackBar(content: Text("Couldn't open the file. Please try again.")));
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = fileUrl;
    final download = downloadUrl;
    if (file == null || download == null) {
      return Text(
        "The file isn't available right now.",
        style: AppTextStyles.bodySmall.copyWith(color: AppColors.textSecondary),
      );
    }
    return Wrap(
      spacing: 8,
      children: [
        TextButton.icon(
          onPressed: () => _open(context, file),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: const Text('View'),
        ),
        TextButton.icon(
          onPressed: () => _open(context, download),
          icon: const Icon(Icons.download_outlined, size: 18),
          label: const Text('Download'),
        ),
        ...actions,
      ],
    );
  }
}
