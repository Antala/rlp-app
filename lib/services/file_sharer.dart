import 'dart:io';
import 'dart:ui';

import 'package:share_plus/share_plus.dart';

/// Hands files to the system share sheet.
class FileSharer {
  const FileSharer();

  /// Completes once the share sheet has closed, whether or not anything was shared.
  ///
  /// [origin] anchors the sheet on iPad.
  Future<void> share(File file, {required String mimeType, Rect? origin}) => SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: mimeType)],
      sharePositionOrigin: origin,
    ),
  );
}
