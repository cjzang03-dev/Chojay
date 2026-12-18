import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/supabase_client.dart';

/// One link between an operator and a guide (`agency_guides`), as the
/// operator sees it on their Guides tab.
class TeamMember {
  const TeamMember({
    required this.relationId,
    required this.guideId,
    required this.name,
    required this.status,
    required this.invitedBy,
    this.joinedAt,
  });

  final String relationId;
  final String guideId;
  final String name;
  final String status; // pending / active
  final String invitedBy; // guide (asked to join) / agency (invited by operator)
  final DateTime? joinedAt;

  bool get isActive => status == 'active';

  /// A guide asked to join and is waiting for this operator to accept.
  bool get awaitsMe => status == 'pending' && invitedBy == 'guide';
}

/// A guide's link to an operator, from the guide's side.
class MyTeamLink {
  const MyTeamLink({
    required this.relationId,
    required this.operatorId,
    required this.operatorName,
    required this.status,
    required this.invitedBy,
  });

  final String relationId;
  final String operatorId;
  final String operatorName;
  final String status;
  final String invitedBy;

  bool get isActive => status == 'active';

  /// The operator invited this guide and is waiting for them to accept.
  bool get awaitsMe => status == 'pending' && invitedBy == 'agency';
}

/// A guide's calendar: confirmed trips (busy) and days they blocked off.
class GuideCalendar {
  const GuideCalendar({required this.booked, required this.blocked});
  final Set<DateTime> booked;
  final Set<DateTime> blocked;
}

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Operator teams, the guide calendar and package removal — the same tables
/// and rules the website uses (RUN_THIS_13 makes the other side accept a
/// team request, and adds delete_my_package).
class TeamRepository {
  String get _uid {
    final id = supabase.auth.currentUser?.id;
    if (id == null) throw StateError('Please sign in again.');
    return id;
  }

  Future<Map<String, String>> _names(List<String> ids) async {
    if (ids.isEmpty) return {};
    final names = <String, String>{};
    try {
      final rows = await supabase.rpc('get_contact_profiles', params: {'profile_ids': ids}) as List;
      for (final r in rows) {
        final n = (r as Map)['full_name'] as String?;
        if (n != null && n.isNotEmpty) names[r['id'] as String] = n;
      }
    } catch (_) {}
    final missing = ids.where((id) => !names.containsKey(id)).toList();
    if (missing.isNotEmpty) {
      final rows = await supabase.rpc('get_public_profiles_by_ids', params: {'profile_ids': missing}) as List;
      for (final r in rows) {
        final n = (r as Map)['full_name'] as String?;
        if (n != null && n.isNotEmpty) names[r['id'] as String] = n;
      }
    }
    return names;
  }

  // ── Operator side ─────────────────────────────────────────────────────────

  Future<List<TeamMember>> fetchTeam() async {
    final rows = await supabase
        .from('agency_guides')
        .select('id, guide_id, status, invited_by, joined_at')
        .eq('agency_id', _uid)
        .order('created_at', ascending: false) as List;
    final names = await _names(rows.map((r) => r['guide_id'] as String).toSet().toList());
    return rows
        .map((r) => TeamMember(
              relationId: r['id'] as String,
              guideId: r['guide_id'] as String,
              name: names[r['guide_id']] ?? 'Guide',
              status: r['status'] as String? ?? 'pending',
              invitedBy: r['invited_by'] as String? ?? 'guide',
              joinedAt: DateTime.tryParse(r['joined_at'] as String? ?? '')?.toLocal(),
            ))
        .toList();
  }

  Future<void> acceptGuide(TeamMember member, String operatorName) async {
    final saved = await supabase
        .from('agency_guides')
        .update({'status': 'active', 'joined_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', member.relationId)
        .select('id') as List;
    if (saved.isEmpty) throw StateError("Couldn't accept ${member.name}. Please try again.");
    await supabase.from('notifications').insert({
      'user_id': member.guideId,
      'title': "You joined an operator's team",
      'message': '$operatorName accepted you onto their team. They can now assign you to trips.',
      'type': 'success',
    });
  }

  Future<void> removeLink(String relationId) async {
    await supabase.from('agency_guides').delete().eq('id', relationId);
  }

  Future<String?> fetchOperatorCode() async {
    final row = await supabase
        .from('agency_listings')
        .select('agency_code')
        .eq('profile_id', _uid)
        .maybeSingle();
    return row?['agency_code'] as String?;
  }

  /// A new code (the old one stops working), saved where guides look it up.
  Future<String> newOperatorCode() async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    final code = List.generate(8, (_) => chars[rnd.nextInt(chars.length)]).join();
    final saved = await supabase
        .from('agency_listings')
        .update({'agency_code': code})
        .eq('profile_id', _uid)
        .select('agency_code') as List;
    if (saved.isEmpty) throw StateError('Your operator listing isn\'t set up yet, so there\'s nowhere to save a code.');
    await supabase.from('profiles').update({'agency_code': code}).eq('id', _uid);
    return code;
  }

  // ── Guide side ────────────────────────────────────────────────────────────

  Future<List<MyTeamLink>> fetchMyLinks() async {
    final rows = await supabase
        .from('agency_guides')
        .select('id, agency_id, status, invited_by')
        .eq('guide_id', _uid) as List;
    final names = await _names(rows.map((r) => r['agency_id'] as String).toSet().toList());
    return rows
        .map((r) => MyTeamLink(
              relationId: r['id'] as String,
              operatorId: r['agency_id'] as String,
              operatorName: names[r['agency_id']] ?? 'Your operator',
              status: r['status'] as String? ?? 'pending',
              invitedBy: r['invited_by'] as String? ?? 'guide',
            ))
        .toList();
  }

  /// Asks to join the operator whose code this is. Returns their name.
  Future<String> joinByCode(String code, String myName) async {
    final clean = code.trim().toUpperCase();
    if (clean.isEmpty) throw StateError('Enter your operator\'s code.');
    final op = await supabase
        .from('agency_listings')
        .select('profile_id, full_name')
        .eq('agency_code', clean)
        .maybeSingle();
    if (op == null) throw StateError('No operator has that code. Check it with your operator.');
    final operatorId = op['profile_id'] as String;
    final operatorName = op['full_name'] as String? ?? 'the operator';
    final existing = await supabase
        .from('agency_guides')
        .select('id')
        .eq('agency_id', operatorId)
        .eq('guide_id', _uid)
        .maybeSingle();
    if (existing != null) return operatorName;
    await supabase.from('agency_guides').insert({
      'agency_id': operatorId,
      'guide_id': _uid,
      'status': 'pending',
      'invited_by': 'guide',
    });
    await supabase.from('notifications').insert({
      'user_id': operatorId,
      'title': 'A guide wants to join you',
      'message': '${myName.trim().isEmpty ? 'A guide' : myName.trim()} used your operator code. Accept them under Guides.',
      'type': 'info',
    });
    return operatorName;
  }

  Future<void> acceptInvite(MyTeamLink link, String myName) async {
    final saved = await supabase
        .from('agency_guides')
        .update({'status': 'active', 'joined_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', link.relationId)
        .select('id') as List;
    if (saved.isEmpty) throw StateError("Couldn't accept the invitation. Please try again.");
    await supabase.from('notifications').insert({
      'user_id': link.operatorId,
      'title': 'A guide joined your team',
      'message': '${myName.trim().isEmpty ? 'A guide' : myName.trim()} accepted your invitation.',
      'type': 'success',
    });
  }

  Future<GuideCalendar> fetchCalendar() async {
    final blockedRows = await supabase.from('guide_availability').select('date').eq('guide_id', _uid) as List;
    final blocked = {
      for (final r in blockedRows)
        if (DateTime.tryParse(r['date'] as String? ?? '') case final d?) _day(d)
    };
    final booked = <DateTime>{};
    final listing = await supabase.from('guide_listings').select('id').eq('user_id', _uid).maybeSingle();
    if (listing != null) {
      final ranges = await supabase.rpc('get_guide_busy_dates', params: {'p_listing_id': listing['id']}) as List;
      for (final r in ranges) {
        final start = DateTime.tryParse((r as Map)['start_date'] as String? ?? '');
        final end = DateTime.tryParse(r['end_date'] as String? ?? '') ?? start;
        if (start == null || end == null) continue;
        for (var d = _day(start); !d.isAfter(_day(end)); d = DateTime(d.year, d.month, d.day + 1)) {
          booked.add(d);
        }
      }
    }
    return GuideCalendar(booked: booked, blocked: blocked);
  }

  /// Blocks the day, or unblocks it if it was blocked. Returns true if now blocked.
  Future<bool> toggleBlocked(DateTime day, {required bool isBlocked}) async {
    if (isBlocked) {
      await supabase.from('guide_availability').delete().eq('guide_id', _uid).eq('date', _iso(day));
      return false;
    }
    await supabase.from('guide_availability').insert({'guide_id': _uid, 'date': _iso(day)});
    return true;
  }

  // ── Packages ──────────────────────────────────────────────────────────────

  Future<void> deletePackage(String id) async {
    try {
      await supabase.rpc('delete_my_package', params: {'p_id': id});
    } catch (e) {
      final text = e.toString();
      if (text.contains('has bookings')) {
        throw StateError('This package has bookings, so it can\'t be deleted. Contact us if you need it taken down.');
      }
      if (text.contains('Could not find the function') || text.contains('PGRST202')) {
        throw StateError('Deleting packages isn\'t switched on yet. Please try again later.');
      }
      rethrow;
    }
  }
}

final teamRepositoryProvider = Provider<TeamRepository>((ref) => TeamRepository());

final myTeamProvider = FutureProvider.autoDispose<List<TeamMember>>(
    (ref) => ref.watch(teamRepositoryProvider).fetchTeam());

final operatorCodeProvider = FutureProvider.autoDispose<String?>(
    (ref) => ref.watch(teamRepositoryProvider).fetchOperatorCode());

final myTeamLinksProvider = FutureProvider.autoDispose<List<MyTeamLink>>(
    (ref) => ref.watch(teamRepositoryProvider).fetchMyLinks());

final guideCalendarProvider = FutureProvider.autoDispose<GuideCalendar>(
    (ref) => ref.watch(teamRepositoryProvider).fetchCalendar());
