import '../../matches/domain/feed_models.dart';
import '../../planner/domain/date_plan.dart';

/// The four steps to Day Out, shown on the locked screen.
const dayOutSteps = [
  'Match with someone',
  'Invite them on a first date',
  'Both say yes',
  'Meet, then both tap "We met"',
];

class DayOutProgress {
  const DayOutProgress({required this.stepsDone, this.pair, this.date});

  /// 0..4 (4 = unlocked).
  final int stepsDone;

  /// The match furthest along, if any.
  final MatchPair? pair;

  /// That pair's most relevant date, if any.
  final DatePlan? date;
}

/// How close the user is to unlocking Day Out, for the match that's furthest along.
DayOutProgress dayOutProgress(List<MatchPair> pairs, List<DatePlan> dates, String me, DateTime now) {
  var best = const DayOutProgress(stepsDone: 0);
  for (final pair in pairs) {
    if (pair.dayOutUnlocked) return DayOutProgress(stepsDone: 4, pair: pair);
    var steps = 1;
    DatePlan? date;
    for (final d in dates.where((d) => d.pairId == pair.id)) {
      final s = switch (d.status) {
        'completed' => 4,
        'accepted' when d.slot.isAfter(now) || d.needsCheckIn(me, now) || d.waitingForOtherCheckIn(me) => 3,
        'proposed' when d.slot.isAfter(now) => 2,
        _ => 1,
      };
      if (s > steps) {
        steps = s;
        date = d;
      }
    }
    if (steps > best.stepsDone) best = DayOutProgress(stepsDone: steps, pair: pair, date: date);
  }
  return best;
}
