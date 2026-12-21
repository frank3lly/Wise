/// Records scheduled timers so tests can fire and inspect them manually.
class FakeTimerScheduler {
  final List<FakeScheduledTimer> timers = [];

  void Function() schedule(Duration delay, void Function() callback) {
    final timer = FakeScheduledTimer(delay, callback);
    timers.add(timer);
    return timer.cancel;
  }

  int get activeCount => timers.where((timer) => timer.active).length;

  FakeScheduledTimer get latestActive =>
      timers.lastWhere((timer) => timer.active);

  void fireLatest() {
    latestActive.fire();
  }
}

class FakeScheduledTimer {
  FakeScheduledTimer(this.delay, this.callback);

  final Duration delay;
  final void Function() callback;
  bool active = true;

  void cancel() {
    active = false;
  }

  void fire() {
    if (!active) return;
    active = false;
    callback();
  }
}
