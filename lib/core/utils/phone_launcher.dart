import 'package:url_launcher/url_launcher.dart';

/// Abre el marcador telefónico del dispositivo con el número real de la otra parte.
Future<bool> launchPhoneDialer(String? rawPhone) async {
  final cleaned = rawPhone?.trim() ?? '';
  if (cleaned.isEmpty) return false;
  final uri = Uri(scheme: 'tel', path: cleaned);
  if (await canLaunchUrl(uri)) {
    return launchUrl(uri);
  }
  return false;
}
