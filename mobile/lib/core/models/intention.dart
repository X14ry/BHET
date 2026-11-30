/// What someone is on BHET for. Shown on every card, profile and connection.
enum Intention {
  friends('FRIENDS', 'Friends'),
  dating('DATING', 'Dating');

  const Intention(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static Intention? fromApi(Object? value) {
    for (final intention in values) {
      if (intention.apiValue == value) return intention;
    }
    return null;
  }
}
