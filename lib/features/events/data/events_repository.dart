import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_client.dart';

/// A festival or event from the admin-managed `events` table (the same
/// rows the website's /festivals page shows).
class BhutanEvent {
  const BhutanEvent({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    this.description,
    this.location,
    this.dzongkhag,
    this.imageUrl,
    this.icon,
  });

  final String id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final String? description;
  final String? location;
  final String? dzongkhag;
  final String? imageUrl;
  final String? icon;

  String get place =>
      (location?.trim().isNotEmpty ?? false) ? location! : (dzongkhag ?? '');

  /// Wikimedia Commons photos are used under licences that require credit;
  /// their file page names the author and licence.
  String? get photoCreditUrl {
    final match = RegExp(
      r'^https://commons\.wikimedia\.org/wiki/Special:FilePath/([^?#]+)',
    ).firstMatch(imageUrl ?? '');
    return match == null
        ? null
        : 'https://commons.wikimedia.org/wiki/File:${match.group(1)}';
  }

  factory BhutanEvent.fromJson(Map<String, dynamic> json) {
    return BhutanEvent(
      id: json['id'] as String,
      name: json['name'] as String,
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: DateTime.parse(json['end_date'] as String),
      description: json['description'] as String?,
      location: json['location'] as String?,
      dzongkhag: json['dzongkhag'] as String?,
      imageUrl: json['image_url'] as String?,
      icon: json['icon'] as String?,
    );
  }
}

class EventsRepository {
  /// Festivals and events that haven't ended yet, soonest first.
  Future<List<BhutanEvent>> fetchUpcoming({int limit = 12}) async {
    final today = DateTime.now().toIso8601String().split('T').first;
    final rows = await supabase
        .from('events')
        .select()
        .gte('end_date', today)
        // Soonest first (postgrest-dart sorts descending unless told otherwise).
        .order('start_date', ascending: true)
        .limit(limit);
    return rows.map(BhutanEvent.fromJson).toList();
  }

  /// Everything from the last 12 months onwards, for the calendar. When next
  /// year's dates haven't been added yet, the calendar shows last year's.
  Future<List<BhutanEvent>> fetchForCalendar() async {
    final now = DateTime.now();
    final from = DateTime(
      now.year - 1,
      now.month,
      now.day,
    ).toIso8601String().split('T').first;
    final rows = await supabase
        .from('events')
        .select()
        .gte('end_date', from)
        .order('start_date', ascending: true)
        .limit(200);
    return rows.map(BhutanEvent.fromJson).toList();
  }
}

final eventsRepositoryProvider = Provider<EventsRepository>(
  (ref) => EventsRepository(),
);

final upcomingEventsProvider = FutureProvider.autoDispose<List<BhutanEvent>>((
  ref,
) {
  return ref.watch(eventsRepositoryProvider).fetchUpcoming();
});

final calendarEventsProvider = FutureProvider.autoDispose<List<BhutanEvent>>((
  ref,
) {
  return ref.watch(eventsRepositoryProvider).fetchForCalendar();
});
