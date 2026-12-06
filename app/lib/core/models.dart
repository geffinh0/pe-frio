import 'api.dart';

class Team {
  Team(this.id, this.name, this.shortName);
  final int id;
  final String name, shortName;
  factory Team.from(Json j) => Team(j['id'] as int, j['name'] as String, (j['short_name'] ?? j['name']) as String);
}

class MatchInfo {
  MatchInfo({required this.id, required this.kickoff, required this.status, required this.home, required this.away,
      this.homeScore, this.awayScore, this.competition = '', this.matchday});
  final int id;
  final DateTime kickoff;
  final String status, competition;
  final Team home, away;
  final int? homeScore, awayScore, matchday;
  bool get started => status == 'live' || status == 'finished';
  /// Ainda dá para palpitar: não começou (o servidor também trava pelo relógio no apito inicial).
  bool get canPredict => status == 'scheduled' && kickoff.isAfter(DateTime.now());
  String get score => homeScore == null ? 'x' : '$homeScore x $awayScore';
  factory MatchInfo.from(Json j) => MatchInfo(
        id: j['id'] as int,
        kickoff: DateTime.parse(j['kickoff_at'] as String).toLocal(),
        status: j['status'] as String,
        home: Team.from(j['home'] as Json),
        away: Team.from(j['away'] as Json),
        homeScore: j['home_score'] as int?,
        awayScore: j['away_score'] as int?,
        competition: (j['competition'] ?? '') as String,
        matchday: j['matchday'] as int?,
      );
}

class UserLite {
  UserLite(this.id, this.username, this.displayName, this.avatarUrl);
  final String id, username;
  final String? displayName, avatarUrl;
  String get name => (displayName?.isNotEmpty ?? false) ? displayName! : '@$username';
  factory UserLite.from(Json j) => UserLite(j['id'] as String, j['username'] as String, j['display_name'] as String?, j['avatar_url'] as String?);
}

class LogItem {
  LogItem({required this.id, required this.author, required this.match, required this.createdAt, this.rating, this.review,
      this.watchedWhere = 'tv', this.watchedHow = 'full', this.isLate = false, this.likes = 0, this.comments = 0, this.likedByMe = false});
  final String id, watchedWhere, watchedHow;
  final UserLite author;
  final MatchInfo match;
  final DateTime createdAt;
  final double? rating;
  final String? review;
  final bool isLate;
  int likes, comments;
  bool likedByMe;
  factory LogItem.from(Json j) => LogItem(
        id: j['id'] as String,
        author: UserLite.from(j['author'] as Json),
        match: MatchInfo.from(j['match'] as Json),
        createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
        rating: (j['rating'] as num?)?.toDouble(),
        review: j['review'] as String?,
        watchedWhere: j['watched_where'] as String,
        watchedHow: j['watched_how'] as String,
        isLate: j['is_late'] as bool? ?? false,
        likes: j['likes_count'] as int? ?? 0,
        comments: j['comments_count'] as int? ?? 0,
        likedByMe: j['liked_by_me'] as bool? ?? false,
      );
}

const whereLabels = {'stadium': 'No estádio', 'tv': 'Na TV', 'streaming': 'Streaming', 'bar': 'No bar', 'radio': 'No rádio'};
const howLabels = {'full': 'Jogo inteiro', 'half': 'Só o 1º tempo', 'highlights': 'Só os gols'};

/// Palpite do usuário em um jogo. `points` fica nulo até o jogo terminar.
class Prediction {
  Prediction({required this.pick, this.homeGoals, this.awayGoals, this.points});
  final String pick; // home | draw | away
  final int? homeGoals, awayGoals, points;
  bool get hasScore => homeGoals != null && awayGoals != null;
  factory Prediction.from(Json j) => Prediction(
        pick: j['pick'] as String,
        homeGoals: j['home_goals'] as int?,
        awayGoals: j['away_goals'] as int?,
        points: j['points'] as int?,
      );
  static Prediction? maybe(dynamic j) => j == null ? null : Prediction.from(Map<String, dynamic>.from(j as Map));

  /// "COR 2 x 1 PAL" ou "vitória do COR" / "empate"
  String describe(MatchInfo m) => hasScore
      ? '${m.home.shortName} $homeGoals x $awayGoals ${m.away.shortName}'
      : switch (pick) { 'home' => 'vitória do ${m.home.shortName}', 'away' => 'vitória do ${m.away.shortName}', _ => 'empate' };
}
