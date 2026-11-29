import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:kaascan/Api/client.dart';
import 'package:kaascan/Api/config.dart';
import 'package:kaascan/services/soma_report.dart';

/// How the face should feel, chosen by the backend from the report itself.
/// warm = good news, steady = doing fine, calm = worth some attention.
/// There is deliberately no alarm tone.
enum ReportTone { warm, steady, calm }

/// One Soma robot's working note on the current question.
class TeamNote {
  const TeamNote(this.agent, this.note);

  /// The agent's key, e.g. mwarimu, animateur or umujyanama.
  final String agent;
  final String note;
}

/// One robot on the report screen, as set up in the admin panel
/// (GET /soma/report/team): the school staff who work on the report.
class TeamMember {
  const TeamMember({required this.agent, required this.name, required this.working, required this.color});

  final String agent;

  /// Already in the parent's language.
  final String name;
  final String working;

  /// A SomaRobotColor name: orange, green, purple, yellow or black.
  final String color;

  static TeamMember? fromJson(Object? j) {
    if (j is! Map) return null;
    final agent = '${j['agent'] ?? ''}'.trim();
    final name = '${j['name'] ?? ''}'.trim();
    if (agent.isEmpty || name.isEmpty) return null;
    return TeamMember(agent: agent, name: name, working: '${j['working'] ?? ''}'.trim(), color: '${j['color'] ?? ''}'.trim());
  }

  static List<TeamMember> listFrom(Object? list) =>
      [for (final t in (list is List ? list : const [])) ?TeamMember.fromJson(t)];
}

/// A follow-up the parent can tap. The backend writes these for this child's
/// report and the conversation so far; tapping one asks [question].
class ReportPrompt {
  const ReportPrompt(this.key, this.label, {this.question = ''});
  final String key;
  final String label;

  /// Sent as the parent's own question; empty for older fixed prompts (sent by [key]).
  final String question;
}

/// One thing Soma says, with what can be tapped next.
class ReportTurn {
  const ReportTurn({
    required this.reply,
    required this.tone,
    required this.prompts,
    required this.asked,
    required this.exchanges,
    required this.closing,
    this.team = const [],
    this.members = const [],
  });

  final String reply;
  final List<TeamNote> team;

  /// The robots this answer was written by (empty when offline).
  final List<TeamMember> members;
  final ReportTone tone;
  final List<ReportPrompt> prompts;
  final List<String> asked;
  final int exchanges;
  final bool closing;

  factory ReportTurn.fromJson(Map<String, dynamic> j) => ReportTurn(
        reply: '${j['reply'] ?? ''}'.trim(),
        tone: switch ('${j['tone']}') {
          'warm' => ReportTone.warm,
          'calm' => ReportTone.calm,
          _ => ReportTone.steady,
        },
        prompts: [
          for (final p in (j['prompts'] as List? ?? const []))
            if (p is Map && '${p['label'] ?? ''}'.trim().isNotEmpty)
              ReportPrompt('${p['key']}', '${p['label']}'.trim(), question: '${p['question'] ?? ''}'.trim()),
        ],
        asked: [for (final a in (j['asked'] as List? ?? const [])) '$a'],
        exchanges: (j['exchanges'] as num?)?.toInt() ?? 0,
        closing: j['closing'] == true,
        team: [
          for (final t in (j['team'] as List? ?? const []))
            if (t is Map && '${t['note'] ?? ''}'.trim().isNotEmpty) TeamNote('${t['agent']}', '${t['note']}'.trim()),
        ],
        members: TeamMember.listFrom(j['team']),
      );
}

/// Talks to POST /soma/report. The report goes only in this request; the
/// backend does not store it.
class SomaReportTalk {
  SomaReportTalk(this.report, this.language);

  final SomaReport report;
  final String language;
  final List<Map<String, String>> _history = [];
  List<String> _asked = [];
  int _exchanges = 0;

  /// Questions the parent has tapped so far this session.
  int get exchanges => _exchanges;

  /// The robots to draw before the first answer; null when the backend can't be reached.
  Future<List<TeamMember>?> team() async {
    try {
      final res = await api_Call.get(
        '$Base_Url/soma/report/team',
        queryParameters: {'lang': language},
        options: Options(receiveTimeout: const Duration(seconds: 8)),
      );
      final members = TeamMember.listFrom((res.data as Map?)?['team']);
      return members.isEmpty ? null : members;
    } catch (_) {
      return null;
    }
  }

  /// [engine]: the parent's model pick, "big" or "nano" (nano: written replies, no AI).
  Future<ReportTurn> say(String key, {String label = '', String question = '', String engine = 'big'}) async {
    if (label.isNotEmpty || question.isNotEmpty) {
      _history.add({'role': 'user', 'text': question.isNotEmpty ? question : label});
    }
    ReportTurn turn;
    try {
      final token = (await SharedPreferences.getInstance()).getString('login_token');
      final res = await api_Call.post(
        '$Base_Url/soma/report',
        data: {
          'report': report.toUiMap(language),
          'key': key,
          if (question.isNotEmpty) 'question': question,
          'asked': _asked,
          'exchanges': _exchanges,
          'history': _history,
          'lang': language,
          'engine': engine,
        },
        options: Options(
          headers: {if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token'},
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      turn = ReportTurn.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (_) {
      turn = _offline(key);
    }
    _asked = turn.asked;
    _exchanges = turn.exchanges;
    if (turn.reply.isNotEmpty) _history.add({'role': 'ai', 'text': turn.reply});
    return turn;
  }

  /// Without the backend: a calm line from the report, never an error face.
  ReportTurn _offline(String key) {
    final rw = language == 'rw';
    final name = report.studentName.split(' ').first;
    final who = name.isEmpty ? (rw ? 'umwana wawe' : 'your child') : name;
    final best = report.strengths.isNotEmpty ? report.strengths.first.shortName : '';
    final reply = key == 'opening'
        ? (rw
            ? 'Wafashe umwanya wo kureba uko $who yitwaye, kandi ibyo ni ingenzi.${best.isEmpty ? '' : ' Yitwara neza cyane muri $best.'}'
            : 'You took time to check on $who today, and that matters.${best.isEmpty ? '' : ' $who does best in $best.'}')
        : (rw
            ? 'Ntabwo nabashije kugera kuri interineti. Raporo yose iri hasi.'
            : 'I could not connect right now. The full report is below.');
    final o = report.overallPercent;
    return ReportTurn(
      reply: reply,
      tone: o >= 70 ? ReportTone.warm : (o >= 55 ? ReportTone.steady : ReportTone.calm),
      prompts: const [],
      asked: _asked,
      exchanges: _exchanges,
      closing: key != 'opening',
    );
  }
}
