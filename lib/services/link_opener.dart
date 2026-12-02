import 'package:url_launcher/url_launcher.dart';

/// Opens a web page outside the app. Returns false when nothing could.
typedef LinkOpener = Future<bool> Function(Uri link);

/// Age Calculator on Google Play, where updates come from.
final playStoreLink = Uri.parse(
  'https://play.google.com/store/apps/details?id=com.chandra.agecalculator',
);

Future<bool> openLinkExternally(Uri link) async {
  try {
    return await launchUrl(link, mode: LaunchMode.externalApplication);
  } on Exception {
    return false;
  }
}
