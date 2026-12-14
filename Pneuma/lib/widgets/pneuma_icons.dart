import 'package:flutter/widgets.dart';

/// Icons from Ben's Pneuma design PDF. Colors follow the current IconTheme.
abstract final class PneumaIcons {
  static const String _fontFamily = 'PneumaIcons';

  static const IconData create = IconData(0xe900, fontFamily: _fontFamily);
  static const IconData circles = IconData(0xe901, fontFamily: _fontFamily);
  static const IconData account = IconData(0xe902, fontFamily: _fontFamily);
  static const IconData feed = IconData(0xe903, fontFamily: _fontFamily);
  static const IconData home = IconData(0xe904, fontFamily: _fontFamily);
  static const IconData prayers = IconData(0xe905, fontFamily: _fontFamily);
  static const IconData goals = IconData(0xe906, fontFamily: _fontFamily);
  static const IconData inbox = IconData(0xe907, fontFamily: _fontFamily);
}
