import 'package:intl/intl.dart';

/// Number, size and time formatting shared by all screens.
abstract final class Fmt {
  static final _time = DateFormat('HH:mm:ss');
  static final _hm = DateFormat('HH:mm');
  static final _dayTime = DateFormat('EEE HH:mm');
  static final _usd = NumberFormat.currency(locale: 'en_US', symbol: r'$');
  static final _brl = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

  static String time(DateTime t) => _time.format(t);
  static String hm(DateTime t) => _hm.format(t);
  static String dayTime(DateTime t) => _dayTime.format(t);

  static String percent(double? v, {int digits = 0}) =>
      v == null ? '--' : '${v.toStringAsFixed(digits)}%';

  static String temp(double? v) => v == null ? '--' : '${v.round()}°C';

  static String ghz(double? v) => v == null ? '--' : '${v.toStringAsFixed(1)} GHz';

  /// Bytes to a compact GB/TB string.
  static String gb(double? gb, {int digits = 1}) {
    if (gb == null) return '--';
    if (gb >= 1000) return '${(gb / 1000).toStringAsFixed(1)} TB';
    return '${gb.toStringAsFixed(digits)} GB';
  }

  /// Network speed in megabytes per second.
  static String speed(double? mbps) {
    if (mbps == null) return '--';
    if (mbps < 1) return '${(mbps * 1000).toStringAsFixed(0)} KB/s';
    return '${mbps.toStringAsFixed(mbps < 10 ? 2 : 1)} MB/s';
  }

  /// 1234567 -> 1.23M
  static String tokens(num? v) {
    if (v == null) return '--';
    final a = v.abs();
    if (a >= 1e9) return '${(v / 1e9).toStringAsFixed(2)}B';
    if (a >= 1e6) return '${(v / 1e6).toStringAsFixed(2)}M';
    if (a >= 1e3) return '${(v / 1e3).toStringAsFixed(a >= 1e5 ? 0 : 1)}K';
    return v.round().toString();
  }

  static String money(double usd, {required bool brl, required double rate}) =>
      brl ? _brl.format(usd * rate) : _usd.format(usd);

  static String usd(double usd) => _usd.format(usd);
  static String brl(double usd, double rate) => _brl.format(usd * rate);

  /// "3h 12m", "45m", "20s".
  static String duration(Duration d) {
    if (d.isNegative) return '0m';
    if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h';
    if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
    if (d.inMinutes >= 1) return '${d.inMinutes}m';
    return '${d.inSeconds}s';
  }

  /// "12s ago", "3m ago".
  static String ago(DateTime? t, DateTime now) {
    if (t == null) return 'never';
    final d = now.difference(t);
    if (d.inSeconds < 2) return 'just now';
    return '${duration(d)} ago';
  }

  /// Text for a usage window reset, as in the Claude desktop app.
  static String resetsIn(DateTime resetsAt, DateTime now) {
    final d = resetsAt.difference(now);
    if (d.inHours < 24) return 'Resets in ${duration(d)}';
    return 'Resets ${dayTime(resetsAt)}';
  }

  /// Signed relative change, e.g. "+12%".
  static String delta(double current, double previous) {
    if (previous <= 0) return current > 0 ? 'new' : '0%';
    final pct = (current - previous) / previous * 100;
    final sign = pct >= 0 ? '+' : '';
    return '$sign${pct.toStringAsFixed(0)}%';
  }
}
