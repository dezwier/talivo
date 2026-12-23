/// What the learner wanted when Premium opened: the top of the screen is about it.
class PremiumFocus {
  /// A vocab pack (`A1.2`); [finished] is the free pack before it, just done.
  const PremiumFocus.pack(String this.pack, {this.finished}) : level = null;

  /// A level of the Course (`A2`); [finished] is the free level before it, just done.
  const PremiumFocus.level(String this.level, {this.finished}) : pack = null;

  /// The pack ``code``; null (nothing in particular) without one.
  static PremiumFocus? ofPack(String? code) => code == null ? null : PremiumFocus.pack(code);

  final String? pack;
  final String? level;
  final String? finished;

  String get code => pack ?? level!;
}
