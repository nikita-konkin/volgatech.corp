import '../mail/mail_config.dart';
import 'session.dart';

/// Selects cabinet and Exchange URLs for the current secure session.
final class SessionEndpoints {
  const SessionEndpoints(this.session);

  final Session session;

  String cabinet(String regular, {required bool demo}) =>
      demo ? _demoOrigin : regular;

  Future<({Uri uri, bool demo})> get ews async {
    final demo = await session.isDemo;
    final url = demo ? '$_demoOrigin/EWS/Exchange.asmx' : kEwsUrl;
    return (uri: Uri.parse(url), demo: demo);
  }

  String get _demoOrigin =>
      session.demoOrigin ?? (throw StateError('Demo host is unavailable'));
}
