import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../common.dart';
import '../../consts.dart';
import '../../models/platform_model.dart';
import '../../models/server_model.dart';

/// The only screen of Aidorix Assistance on Android: someone gets help on this device, a TV box
/// most of the time. Everything must be readable from a sofa and usable with a remote control.
/// Nobody connects without a person accepting here, every time.
class AssistancePage extends StatefulWidget {
  const AssistancePage({Key? key}) : super(key: key);

  @override
  State<AssistancePage> createState() => _AssistancePageState();
}

const _green = Color(0xFF2ED5A9);
const _muted = Color(0xFFB4C2D3);
const _panel = Color(0xFF14243A);
const _alert = Color(0xFFFFB4A8);

const _texts = {
  'fr': {
    'consentTitle':
        'Autoriser le contrôle de cet appareil',
    'consentWhat':
        'Aidorix Assistance utilise le service d’accessibilité d’Android (AccessibilityService). Il sert à une seule chose : permettre au technicien que vous avez accepté de toucher l’écran, d’appuyer sur les touches et de déplacer la sélection à votre place.',
    'consentData':
        'Pour cela, le service peut lire ce qui est affiché à l’écran et faire des gestes, seulement pendant une connexion que vous avez acceptée. Le technicien voit votre écran et peut enregistrer la session. Aidorix ne garde pas ces informations et ne les vend pas.',
    'consentChoice':
        'Vous pouvez refuser : le technicien verra l’écran sans pouvoir l’utiliser. Vous pouvez aussi désactiver ce service à tout moment dans les réglages.',
    'consentYes':
        'J’accepte, ouvrir les réglages',
    'consentNo':
        'Non merci',
    'privacy':
        'Confidentialité : aidorix.com/confidentialite',
    'intro': 'Un technicien peut voir et utiliser cet appareil pour vous aider.',
    'warning':
        'Une banque, une administration ou un inconnu qui vous appelle ne doit jamais vous demander cet identifiant.',
    'start': 'Démarrer l’assistance',
    'startTip': 'L’appareil vous demande ensuite de partager l’écran. Acceptez.',
    'waiting': 'Acceptez de partager l’écran pour continuer.',
    'again': 'Demander de nouveau',
    'id': 'Donnez cet identifiant à votre technicien',
    'connecting': 'Connexion au service en cours',
    'offline': 'Pas de connexion. Vérifiez Internet sur cet appareil.',
    'ready': 'Prêt. Gardez cet écran ouvert jusqu’à la demande du technicien.',
    'inputOff': 'Le technicien pourra voir l’écran, mais pas l’utiliser.',
    'inputTip': 'Dans la liste, ouvrez « Aidorix Assistance » et activez-le, puis revenez ici.',
    'inputOn': 'Le technicien pourra utiliser cet appareil.',
    'allowInput': 'Autoriser le contrôle',
    'stop': 'Arrêter l’assistance',
    'ask': 'veut voir et utiliser cet appareil',
    'askFile': 'veut échanger des fichiers avec cet appareil',
    'askOther': 'demande un autre accès à cet appareil',
    'askTip': 'Acceptez seulement si vous parlez avec cette personne en ce moment.',
    'accept': 'Accepter',
    'refuse': 'Refuser',
    'connected': 'est connecté à cet appareil',
    'disconnect': 'Couper la connexion',
    'source': 'Version modifiée de RustDesk, licence AGPL-3.0. Code source : github.com/labiadh82/assistance-distance',
  },
  'en': {
    'consentTitle':
        'Allow control of this device',
    'consentWhat':
        'Aidorix Assistance uses the Android accessibility service (AccessibilityService API). It has one purpose: letting the technician you accepted touch the screen, press keys and move the selection for you.',
    'consentData':
        'To do this, the service can read what is shown on the screen and perform gestures, only during a connection you accepted. The technician sees your screen and can record the session. Aidorix does not keep this information and does not sell it.',
    'consentChoice':
        'You can refuse: the technician will see the screen but cannot use it. You can also turn this service off at any time in the settings.',
    'consentYes':
        'I agree, open settings',
    'consentNo':
        'No thanks',
    'privacy':
        'Privacy: aidorix.com/confidentialite',
    'intro': 'A technician can see and use this device to help you.',
    'warning':
        'A bank, a public office or a stranger who calls you must never ask for this ID.',
    'start': 'Start assistance',
    'startTip': 'The device then asks you to share the screen. Accept.',
    'waiting': 'Accept to share the screen to continue.',
    'again': 'Ask again',
    'id': 'Give this ID to your technician',
    'connecting': 'Connecting to the service',
    'offline': 'No connection. Check the Internet on this device.',
    'ready': 'Ready. Keep this screen open until the technician’s request.',
    'inputOff': 'The technician will see the screen but cannot use it.',
    'inputTip': 'In the list, open “Aidorix Assistance”, turn it on, then come back here.',
    'inputOn': 'The technician will be able to use this device.',
    'allowInput': 'Allow control',
    'stop': 'Stop assistance',
    'ask': 'wants to see and use this device',
    'askFile': 'wants to exchange files with this device',
    'askOther': 'asks for another kind of access to this device',
    'askTip': 'Accept only if you are talking with this person right now.',
    'accept': 'Accept',
    'refuse': 'Refuse',
    'connected': 'is connected to this device',
    'disconnect': 'End the connection',
    'source': 'Modified version of RustDesk, AGPL-3.0 licence. Source code: github.com/labiadh82/assistance-distance',
  },
  'ar': {
    'consentTitle':
        'السماح بالتحكم في هذا الجهاز',
    'consentWhat':
        'يستعمل Aidorix Assistance خدمة إمكانية الوصول في أندرويد (AccessibilityService). لها غرض واحد: السماح للفني الذي وافقت عليه بلمس الشاشة والضغط على الأزرار وتحريك التحديد نيابة عنك.',
    'consentData':
        'لهذا يمكن للخدمة قراءة ما يظهر على الشاشة وتنفيذ الحركات، فقط أثناء اتصال وافقت عليه. يرى الفني شاشتك ويمكنه تسجيل الجلسة. لا يحتفظ Aidorix بهذه المعلومات ولا يبيعها.',
    'consentChoice':
        'يمكنك الرفض: سيرى الفني الشاشة دون أن يستطيع استعمالها. ويمكنك أيضًا إيقاف هذه الخدمة في أي وقت من الإعدادات.',
    'consentYes':
        'أوافق، افتح الإعدادات',
    'consentNo':
        'لا شكرًا',
    'privacy':
        'الخصوصية: aidorix.com/confidentialite',
    'intro': 'يمكن للفني رؤية هذا الجهاز واستعماله لمساعدتك.',
    'warning': 'لا يحق لأي بنك أو إدارة أو شخص مجهول يتصل بك أن يطلب منك هذا المعرّف.',
    'start': 'بدء المساعدة',
    'startTip': 'سيطلب منك الجهاز بعد ذلك مشاركة الشاشة. وافق.',
    'waiting': 'وافق على مشاركة الشاشة للمتابعة.',
    'again': 'إعادة الطلب',
    'id': 'أعطِ هذا المعرّف للفني',
    'connecting': 'جارٍ الاتصال بالخدمة',
    'offline': 'لا يوجد اتصال. تحقق من الإنترنت على هذا الجهاز.',
    'ready': 'جاهز. اترك هذه الشاشة مفتوحة إلى أن يصل طلب الفني.',
    'inputOff': 'سيرى الفني الشاشة لكنه لن يستطيع استعمالها.',
    'inputTip': 'في القائمة، افتح «Aidorix Assistance» وفعّله، ثم ارجع إلى هنا.',
    'inputOn': 'سيستطيع الفني استعمال هذا الجهاز.',
    'allowInput': 'السماح بالتحكم',
    'stop': 'إيقاف المساعدة',
    'ask': 'يريد رؤية هذا الجهاز واستعماله',
    'askFile': 'يريد تبادل الملفات مع هذا الجهاز',
    'askOther': 'يطلب نوعًا آخر من الوصول إلى هذا الجهاز',
    'askTip': 'وافق فقط إذا كنت تتحدث مع هذا الشخص الآن.',
    'accept': 'موافقة',
    'refuse': 'رفض',
    'connected': 'متصل بهذا الجهاز',
    'disconnect': 'قطع الاتصال',
    'source': 'نسخة معدّلة من RustDesk برخصة AGPL-3.0. الشيفرة: github.com/labiadh82/assistance-distance',
  },
};

class _AssistancePageState extends State<AssistancePage> {
  Timer? _timer;
  bool _consent = false;
  final _language = PlatformDispatcher.instance.locale.languageCode;

  String t(String key) => (_texts[_language] ?? _texts['en']!)[key]!;

  @override
  void initState() {
    super.initState();
    _timer = periodic_immediate(const Duration(seconds: 3), () async {
      await gFFI.serverModel.fetchID();
      await gFFI.invokeMethod('check_service');
    });
    gFFI.serverModel.checkAndroidPermission();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start(ServerModel model) async {
    await model.checkRequestNotificationPermission();
    await model.startService();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: _language == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: MyTheme.navy,
        body: SafeArea(
          child: ChangeNotifierProvider.value(
            value: gFFI.serverModel,
            child: Consumer<ServerModel>(
              builder: (context, model, _) => LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  controller: model.controller,
                  padding: EdgeInsets.symmetric(
                      horizontal: box.maxWidth * 0.06, vertical: 24),
                  child: Center(
                    child: Container(
                      width: double.infinity,
                      constraints: BoxConstraints(
                          maxWidth: 820,
                          minHeight: (box.maxHeight - 48).clamp(0, 5000).toDouble()),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: _content(model, box.maxWidth > 700),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(ServerModel model, bool wide) {
    final clients = model.clients.where((c) => !c.disconnected).toList();
    final request = clients.where((c) => !c.authorized).firstOrNull;
    // Accepted before the screen can be shown, a technician would see nothing.
    if (request != null && model.mediaOk) return _request(model, request);
    if (_consent && !model.inputOk) return _askConsent();
    if (clients.isNotEmpty) return _connected(model, clients);
    return [
      _text('Aidorix Assistance', wide ? 30 : 25, weight: FontWeight.w700),
      const SizedBox(height: 10),
      if (!model.isStart) ...[
        _text(t('intro'), 19),
        const SizedBox(height: 18),
        _box(Icons.warning_amber_rounded, t('warning'), _alert),
        const SizedBox(height: 24),
        _Button(
            key: const ValueKey('start'),
            label: t('start'),
            primary: true,
            autofocus: true,
            onPressed: () => _start(model)),
        const SizedBox(height: 12),
        _text(t('startTip'), 16, color: _muted),
      ] else if (!model.mediaOk) ...[
        _text(t('waiting'), 20),
        const SizedBox(height: 22),
        _buttons([
          _Button(
              key: const ValueKey('again'),
              label: t('again'),
              primary: true,
              autofocus: true,
              onPressed: () => _start(model)),
          _Button(label: t('stop'), onPressed: model.stopService),
        ]),
      ] else ...[
        _text(t('id'), 19, color: _muted),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: _text(
                model.serverId.text.isEmpty ? '-' : model.serverId.text,
                wide ? 68 : 46,
                weight: FontWeight.w700,
                color: _green),
          ),
        ),
        const SizedBox(height: 6),
        _text(
            model.connectStatus > 0
                ? t('ready')
                : model.connectStatus < 0
                    ? t('offline')
                    : t('connecting'),
            18,
            color: model.connectStatus < 0 ? _alert : Colors.white),
        const SizedBox(height: 20),
        _box(
            model.inputOk
                ? Icons.check_circle_outline
                : Icons.touch_app_outlined,
            model.inputOk
                ? t('inputOn')
                : '${t('inputOff')} ${t('inputTip')}',
            model.inputOk ? _green : Colors.white),
        const SizedBox(height: 20),
        _buttons([
          if (!model.inputOk)
            _Button(
                key: const ValueKey('input'),
                label: t('allowInput'),
                primary: true,
                autofocus: true,
                onPressed: () => setState(() => _consent = true)),
          _Button(
              key: const ValueKey('stop'),
              label: t('stop'),
              autofocus: model.inputOk,
              onPressed: model.stopService),
        ]),
      ],
      const SizedBox(height: 30),
      _text('${t('privacy')}\n${t('source')}', 12, color: _muted),
    ];
  }

  /// Google Play asks for this explanation, and a clear yes, before the accessibility settings open.
  List<Widget> _askConsent() => [
        _text(t('consentTitle'), 28, weight: FontWeight.w700),
        const SizedBox(height: 14),
        _text(t('consentWhat'), 18),
        const SizedBox(height: 12),
        _text(t('consentData'), 18),
        const SizedBox(height: 12),
        _text(t('consentChoice'), 18, color: _muted),
        const SizedBox(height: 22),
        _buttons([
          _Button(
              key: const ValueKey('consentYes'),
              label: t('consentYes'),
              primary: true,
              autofocus: true,
              onPressed: () {
                setState(() => _consent = false);
                AndroidPermissionManager.startAction(
                    kActionAccessibilitySettings);
              }),
          _Button(
              key: const ValueKey('consentNo'),
              label: t('consentNo'),
              onPressed: () => setState(() => _consent = false)),
        ]),
      ];

  List<Widget> _request(ServerModel model, Client client) => [
        _text(client.name, 34, weight: FontWeight.w700),
        _text(
            t(client.isFileTransfer
                ? 'askFile'
                : client.isTerminal || client.isViewCamera
                    ? 'askOther'
                    : 'ask'),
            24),
        const SizedBox(height: 6),
        _text(client.peerId, 16, color: _muted),
        const SizedBox(height: 18),
        _box(Icons.warning_amber_rounded, t('askTip'), _alert),
        const SizedBox(height: 26),
        // Refusing comes first: pressing OK twice by mistake must not let anyone in.
        _buttons([
          _Button(
              key: ValueKey('refuse${client.id}'),
              label: t('refuse'),
              autofocus: true,
              onPressed: () => model.sendLoginResponse(client, false)),
          _Button(
              key: ValueKey('accept${client.id}'),
              label: t('accept'),
              primary: true,
              onPressed: () => model.sendLoginResponse(client, true)),
        ]),
      ];

  List<Widget> _connected(ServerModel model, List<Client> clients) => [
        for (final client in clients) ...[
          _text(client.name, 32, weight: FontWeight.w700),
          _text(t('connected'), 22),
          const SizedBox(height: 18),
          _Button(
              key: ValueKey('end${client.id}'),
              label: t('disconnect'),
              autofocus: client == clients.first,
              onPressed: () {
                bind.cmCloseConnection(connId: client.id);
                gFFI.invokeMethod('cancel_notification', client.id);
              }),
          const SizedBox(height: 24),
        ],
        if (!model.inputOk) ...[
          _box(Icons.touch_app_outlined, '${t('inputOff')} ${t('inputTip')}',
              Colors.white),
          const SizedBox(height: 16),
          _Button(
              label: t('allowInput'),
              primary: true,
              onPressed: () => setState(() => _consent = true)),
        ],
      ];

  Widget _text(String value, double size,
          {Color color = Colors.white, FontWeight? weight}) =>
      Text(value,
          style: TextStyle(
              color: color, fontSize: size, height: 1.35, fontWeight: weight));

  Widget _buttons(List<Widget> children) =>
      Wrap(spacing: 14, runSpacing: 12, children: children);

  Widget _box(IconData icon, String value, Color color) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: _panel, borderRadius: BorderRadius.circular(8)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(width: 14),
          Expanded(child: _text(value, 17)),
        ]),
      );
}

/// A button whose focus shows from across the room.
class _Button extends StatefulWidget {
  const _Button(
      {Key? key,
      required this.label,
      required this.onPressed,
      this.primary = false,
      this.autofocus = false})
      : super(key: key);

  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final bool autofocus;

  @override
  State<_Button> createState() => _ButtonState();
}

class _ButtonState extends State<_Button> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: _focused ? Colors.white : Colors.transparent, width: 4),
      ),
      child: ElevatedButton(
        autofocus: widget.autofocus,
        onFocusChange: (value) => setState(() => _focused = value),
        onPressed: widget.onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: widget.primary ? _green : const Color(0xFF2A3F5C),
          foregroundColor: widget.primary ? MyTheme.navy : Colors.white,
          elevation: 0,
          minimumSize: const Size(150, 56),
          padding: const EdgeInsets.symmetric(horizontal: 26),
          textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
        child: Text(widget.label),
      ),
    );
  }
}
