import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:url_launcher/url_launcher.dart';

String newMeetingUrl() {
  const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
  final random = Random.secure();
  String part() =>
      List.generate(4, (_) => chars[random.nextInt(chars.length)]).join();
  return '$kMeetingServer/${part()}-${part()}-${part()}';
}

class MeetingButton extends StatelessWidget {
  const MeetingButton({Key? key}) : super(key: key);

  Future<void> _start() async {
    final url = newMeetingUrl();
    await Clipboard.setData(ClipboardData(text: url));
    if (await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)) {
      showToast(translate('aidorix_meeting_copied'));
    } else {
      showToast(translate('Failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 16, 12),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _start,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          icon: const Icon(Icons.videocam_outlined, size: 18),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(translate('aidorix_meeting')),
          ),
        ),
      ),
    );
  }
}

class ScamWarning extends StatelessWidget {
  const ScamWarning({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 4, 16, 12),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0x1FE08A00),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFE08A00)),
      ),
      child: Text(
        translate('aidorix_scam_tip'),
        style: const TextStyle(fontSize: 12, height: 1.35),
      ),
    );
  }
}
