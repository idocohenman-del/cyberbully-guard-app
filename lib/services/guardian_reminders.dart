import '../models/family.dart';

/// Things a guardian may want to follow up on, built from data the app
/// already has. Pure Dart: unit-tested in test/round3_logic_test.dart.
enum ReminderKind { helpRequest, needsReply, unanswered, protectionOff, listenerPaused }

class Reminder {
  const Reminder(this.kind, this.childId, this.childName, this.title, this.body, {this.at});
  final ReminderKind kind;
  final String childId;
  final String childName;
  final String title;
  final String body;
  final DateTime? at;

  /// Help first, then things the guardian has to answer, then the rest.
  int get rank => kind.index;
}

class GuardianReminders {
  GuardianReminders._();

  /// After this long without an answer a guardian's check-in is "unanswered".
  static const unansweredAfter = Duration(hours: 6);

  /// Older than this it no longer nags.
  static const forgetAfter = Duration(days: 3);

  static List<Reminder> fromCheckins(List<CheckIn> list, DateTime now) {
    final out = <Reminder>[];
    final unansweredPerChild = <String>{};
    for (final c in list) {
      final at = c.createdAt;
      if (at != null && now.difference(at) > forgetAfter) continue;
      if (c.isHelp && !c.acknowledged) {
        out.add(Reminder(ReminderKind.helpRequest, c.childId, c.childName,
            '${c.childName} asked for help',
            c.note?.trim().isNotEmpty == true
                ? 'Their note: "${c.note!.trim()}"'
                : 'Reach out to them soon. Mark it as seen in Check-ins.',
            at: c.respondedAt ?? at));
      } else if (c.needsAck && c.response != 'ok') {
        out.add(Reminder(
            ReminderKind.needsReply,
            c.childId,
            c.childName,
            c.response == 'talk' ? '${c.childName} would like to talk' : '${c.childName} sent you a signal',
            'Open Check-ins to see it and let them know you saw it.',
            at: c.respondedAt ?? at));
      } else if (!c.fromChild &&
          c.response == null &&
          at != null &&
          now.difference(at) >= unansweredAfter &&
          unansweredPerChild.add(c.childId)) {
        out.add(Reminder(ReminderKind.unanswered, c.childId, c.childName,
            '${c.childName} hasn\'t answered your check-in',
            'Sent ${_ago(at, now)}. Maybe ask in person, or send a gentler one.',
            at: at));
      }
    }
    return out;
  }

  /// [children]: (id, name, protection) of linked children.
  static List<Reminder> fromProtection(
      List<(String, String, Protection)> children, Map<String, Duration?> since) {
    final out = <Reminder>[];
    for (final (id, name, p) in children) {
      if (p.state == 'attention') {
        // Server (night round 5): access is on but Android paused the listener.
        final reason = p.reasons.where((r) => r.toLowerCase().contains('listener'));
        if (reason.isNotEmpty) {
          out.add(Reminder(
            ReminderKind.listenerPaused,
            id,
            name,
            'Protection is paused on $name\'s phone',
            '${reason.first} Ask $name to open CyberBully Guard once.',
          ));
        }
        continue;
      }
      if (p.state != 'off' && p.state != 'silent') continue;
      final d = since[id];
      final how = d == null || d < const Duration(minutes: 1) ? '' : ' for ${_dur(d)}';
      out.add(Reminder(
        ReminderKind.protectionOff,
        id,
        name,
        p.state == 'off'
            ? 'Protection is off on $name\'s phone$how'
            : '$name\'s phone hasn\'t checked in$how',
        p.reasons.isNotEmpty
            ? p.reasons.first
            : 'Ask them to open CyberBully Guard and use "Test protection".',
      ));
    }
    return out;
  }

  static List<Reminder> sorted(Iterable<Reminder> all) {
    final list = all.toList();
    list.sort((a, b) {
      final r = a.rank.compareTo(b.rank);
      if (r != 0) return r;
      final ta = a.at, tb = b.at;
      if (ta == null || tb == null) return 0;
      return tb.compareTo(ta);
    });
    return list;
  }

  static String _ago(DateTime t, DateTime now) {
    final d = now.difference(t);
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return d.inDays == 1 ? 'yesterday' : '${d.inDays} days ago';
  }

  static String _dur(Duration d) {
    if (d.inHours < 1) return '${d.inMinutes} min';
    if (d.inHours < 48) return '${d.inHours} h';
    return '${d.inDays} days';
  }
}
