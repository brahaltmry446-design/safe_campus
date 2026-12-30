import 'campus_client.dart' show ApiException, Json;
import 'session.dart';

class RepairRating {
  const RepairRating({required this.stars, required this.comment, this.createdAt});

  final int stars;
  final String comment;
  final DateTime? createdAt;

  factory RepairRating.fromJson(Json json) {
    final stars = json['Stars'];
    if (stars is! int || stars < 1 || stars > 5) {
      throw const ApiException('Invalid repair rating');
    }
    return RepairRating(
      stars: stars,
      comment: (json['Comment'] ?? '').toString(),
      createdAt: DateTime.tryParse((json['CreatedAt'] ?? '').toString()),
    );
  }
}

class RepairRatingState {
  const RepairRatingState({
    required this.rating, required this.canRate, required this.eligible,
  });

  final RepairRating? rating;
  final bool canRate;
  final bool eligible;

  factory RepairRatingState.fromJson(Json json) {
    final raw = json['rating'];
    if (raw != null && raw is! Json) {
      throw const ApiException('Invalid repair rating response');
    }
    if (json['canRate'] is! bool || json['eligible'] is! bool) {
      throw const ApiException('Invalid repair rating response');
    }
    return RepairRatingState(
      rating: raw == null ? null : RepairRating.fromJson(raw as Json),
      canRate: json['canRate'] as bool,
      eligible: json['eligible'] as bool,
    );
  }
}

abstract interface class RepairRatingGateway {
  Future<RepairRatingState> load(String reportId);
  Future<RepairRatingState> submit(String reportId, int stars, String comment);
}

class RepairRatingApi implements RepairRatingGateway {
  const RepairRatingApi();

  String _path(String reportId) =>
      '/repair-ratings/${Uri.encodeComponent(reportId.replaceFirst(RegExp(r'^#'), '').trim())}';

  RepairRatingState _decode(Object? data) {
    if (data is! Json) throw const ApiException('Invalid repair rating response');
    return RepairRatingState.fromJson(data);
  }

  @override
  Future<RepairRatingState> load(String reportId) async =>
      _decode(await api.request('GET', _path(reportId)));

  @override
  Future<RepairRatingState> submit(String reportId, int stars, String comment) async =>
      _decode(await api.request('POST', _path(reportId),
        body: {'stars': stars, 'comment': comment}));
}
