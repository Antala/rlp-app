import 'package:rlp_app/domain/speaker_picture.dart';

/// Two made-up ids that derive the same picture and colour.
(String, String) collidingIds() {
  final seen = <PictureChoice, String>{};
  for (var n = 0; ; n++) {
    final id = 'spk-${n.toRadixString(16).padLeft(6, '0')}';
    final earlier = seen[derivedChoice(id)];
    if (earlier != null) return (earlier, id);
    seen[derivedChoice(id)] = id;
  }
}
