import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_client.dart';

/// Everything the admin dashboard in the app reads and changes. Each action
/// does what the website's admin pages do (same database changes, same
/// notifications), so it doesn't matter which one the admin uses. The
/// database only allows these for admin accounts.

DateTime? _date(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
String? _str(dynamic v) {
  final s = v?.toString().trim();
  return (s == null || s.isEmpty) ? null : s;
}

String? _embeddedName(dynamic embed, [String key = 'full_name']) {
  final row = embed is List ? (embed.isEmpty ? null : embed.first) : embed;
  return row is Map ? _str(row[key]) : null;
}

/// An operator or guide (or traveller) waiting for their ID to be checked.
bool _looksLikePdf(Uint8List b) {
  final end = b.length < 1024 ? b.length - 4 : 1020;
  for (var i = 0; i < end; i++) {
    if (b[i] == 0x25 && b[i + 1] == 0x50 && b[i + 2] == 0x44 && b[i + 3] == 0x46 && b[i + 4] == 0x2D) return true;
  }
  return false;
}

/// One side of an ID document, held in memory only.
class IdDocumentFile {
  const IdDocumentFile({required this.label, required this.bytes, required this.isPdf});
  final String label;
  final Uint8List bytes;
  final bool isPdf;
}

class PendingPerson {
  const PendingPerson({
    required this.id,
    required this.name,
    this.email,
    this.userType,
    this.documentType,
    this.documentPath,
    this.documentBackPath,
    this.submittedAt,
    this.country,
    this.licenseNumber,
    this.businessReg,
    this.cidNumber,
  });

  final String id;
  final String name;
  final String? email;
  final String? userType;
  final String? documentType;
  final String? documentPath;
  final String? documentBackPath;
  final DateTime? submittedAt;
  final String? country;
  final String? licenseNumber;
  final String? businessReg;
  final String? cidNumber;

  String get roleLabel => switch (userType) {
        'operator' => 'Tour operator',
        'guide' => 'Guide',
        'tourist' => 'Traveller',
        _ => 'Account',
      };

  String get documentLabel => switch (documentType) {
        'passport' => 'Passport',
        'national_id' => 'National ID card',
        'cid_card' => 'CID card',
        'guide_license' => 'Guide licence (Department of Tourism)',
        'business_registration' => 'Business registration certificate',
        _ => 'ID document',
      };

  factory PendingPerson.fromJson(Map<String, dynamic> j) => PendingPerson(
        id: j['id'] as String,
        name: _str(j['full_name']) ?? 'Unnamed account',
        email: _str(j['email']),
        userType: _str(j['user_type']),
        documentType: _str(j['verification_document_type']),
        documentPath: _str(j['verification_document_path']),
        documentBackPath: _str(j['verification_document_back_path']),
        submittedAt: _date(j['verification_submitted_at']),
        country: _str(j['country']),
        licenseNumber: _str(j['license_number']),
        businessReg: _str(j['business_reg']),
        cidNumber: _str(j['cid_number']),
      );
}

/// A package an operator wrote and sent for review.
class PendingPackage {
  const PendingPackage({
    required this.id,
    required this.title,
    this.operatorId,
    this.operatorName,
    this.durationDays,
    this.price,
    this.coverUrl,
    this.createdAt,
  });

  final String id;
  final String title;
  final String? operatorId;
  final String? operatorName;
  final int? durationDays;
  final String? price;
  final String? coverUrl;
  final DateTime? createdAt;
}

/// An operator asking to run one of our itineraries.
class PendingApplication {
  const PendingApplication({
    required this.id,
    required this.operatorId,
    required this.operatorName,
    required this.itineraryTitle,
    this.itineraryId,
    this.appliedAt,
  });

  final String id;
  final String operatorId;
  final String operatorName;
  final String itineraryTitle;
  final String? itineraryId;
  final DateTime? appliedAt;
}

/// A traveller asking for a trip: either "plan me a trip" or "I want this
/// itinerary, but it has no operator yet".
class TripRequest {
  const TripRequest({
    required this.id,
    required this.touristId,
    required this.touristName,
    required this.status,
    this.itineraryId,
    this.itineraryTitle,
    this.destinationType,
    this.travelStyle,
    this.foodPreference,
    this.guidePreference,
    this.groupSize,
    this.budget,
    this.preferredDates,
    this.notes,
    this.createdAt,
  });

  final String id;
  final String touristId;
  final String touristName;
  final String status;
  final String? itineraryId;
  final String? itineraryTitle;
  final String? destinationType;
  final String? travelStyle;
  final String? foodPreference;
  final String? guidePreference;
  final int? groupSize;
  final String? budget;
  final String? preferredDates;
  final String? notes;
  final DateTime? createdAt;

  String get title => itineraryTitle != null
      ? 'Wants "$itineraryTitle"'
      : '${destinationType ?? 'Custom'} trip';

  factory TripRequest.fromJson(Map<String, dynamic> j) => TripRequest(
        id: j['id'] as String,
        touristId: j['tourist_id'] as String,
        touristName: _embeddedName(j['profiles']) ?? 'A traveller',
        status: _str(j['status']) ?? 'pending',
        itineraryId: _str(j['itinerary_id']),
        itineraryTitle: _embeddedName(j['itineraries'], 'title'),
        destinationType: _str(j['destination_type']),
        travelStyle: _str(j['travel_style']),
        foodPreference: _str(j['food_preference']),
        guidePreference: _str(j['guide_preference']),
        groupSize: (j['group_size'] as num?)?.toInt(),
        budget: _str(j['budget_range']),
        preferredDates: _str(j['preferred_dates']),
        notes: _str(j['notes']),
        createdAt: _date(j['created_at']),
      );
}

class OperatorChoice {
  const OperatorChoice({required this.id, required this.name});
  final String id;
  final String name;
}

class FeedbackItem {
  const FeedbackItem({required this.id, required this.name, required this.message, this.userType, this.category, this.createdAt});
  final String id;
  final String name;
  final String message;
  final String? userType;
  final String? category;
  final DateTime? createdAt;

  factory FeedbackItem.fromJson(Map<String, dynamic> j) => FeedbackItem(
        id: j['id'].toString(),
        name: _str(j['user_name']) ?? 'Anonymous',
        message: _str(j['message']) ?? _str(j['content']) ?? _str(j['text']) ?? '',
        userType: _str(j['user_type']),
        category: _str(j['category']),
        createdAt: _date(j['created_at']),
      );
}

class ContactMessage {
  const ContactMessage({required this.id, required this.name, required this.message, this.email, this.createdAt});
  final String id;
  final String name;
  final String message;
  final String? email;
  final DateTime? createdAt;

  factory ContactMessage.fromJson(Map<String, dynamic> j) => ContactMessage(
        id: j['id'].toString(),
        name: _str(j['name']) ?? 'Someone',
        message: _str(j['message']) ?? '',
        email: _str(j['email']),
        createdAt: _date(j['created_at']),
      );
}

class AdminRepository {
  String get _uid {
    final id = supabase.auth.currentUser?.id;
    if (id == null) throw StateError('Please sign in again.');
    return id;
  }

  Future<void> _notify(String userId, String title, String message, String type) async {
    // A failed notification shouldn't undo the decision itself.
    try {
      await supabase.from('notifications').insert({'user_id': userId, 'title': title, 'message': message, 'type': type});
    } catch (_) {}
  }

  Future<Map<String, String>> _names(Iterable<String> ids) async {
    final unique = ids.toSet().toList();
    if (unique.isEmpty) return {};
    final rows = await supabase.from('profiles').select('id, full_name').inFilter('id', unique);
    return {for (final r in rows) r['id'] as String: _str(r['full_name']) ?? 'Operator'};
  }

  // ── People waiting for their ID check ──────────────────────────────────────

  Future<List<PendingPerson>> fetchPendingPeople() async {
    final rows = await supabase
        .from('profiles')
        .select('id, full_name, email, user_type, verification_document_type, verification_document_path, '
            'verification_document_back_path, verification_submitted_at, country, license_number, business_reg, cid_number')
        .eq('verification_status', 'pending')
        .or('is_admin.is.null,is_admin.eq.false')
        .order('verification_submitted_at', ascending: true);
    return rows
        .map(PendingPerson.fromJson)
        // Same as the website: partners always, travellers once they've sent a document.
        .where((p) => p.documentPath != null || p.userType == 'guide' || p.userType == 'operator')
        .toList();
  }

  /// The document files themselves (front, then back if there is one),
  /// downloaded into memory so they open inside the app. Nothing is saved
  /// on the phone and no link to the private bucket is ever opened.
  Future<List<IdDocumentFile>> documentFiles(PendingPerson p) async {
    final files = <IdDocumentFile>[];
    final paths = [p.documentPath, p.documentBackPath];
    for (var i = 0; i < paths.length; i++) {
      final path = paths[i];
      if (path == null) continue;
      final bytes = await supabase.storage.from('verification-documents').download(path);
      files.add(IdDocumentFile(
        label: p.documentBackPath == null ? 'Document' : (i == 0 ? 'Front side' : 'Back side'),
        bytes: bytes,
        // Decide by the file's contents, not its name: a PDF has "%PDF-" near the start.
        isPdf: _looksLikePdf(bytes),
      ));
    }
    return files;
  }

  /// Approves their ID and puts their public listing live. Returns a warning
  /// if the listing couldn't be made public.
  Future<String?> approvePerson(PendingPerson p) async {
    final partner = p.userType == 'guide' || p.userType == 'operator';
    final updated = await supabase
        .from('profiles')
        .update({
          'verification_status': 'approved',
          'verification_rejection_reason': null,
          'verification_reviewed_at': DateTime.now().toUtc().toIso8601String(),
          'verification_reviewed_by': _uid,
          if (partner) 'status': 'active',
        })
        .eq('id', p.id)
        .select('verification_status');
    if ((updated as List).isEmpty || updated.first['verification_status'] != 'approved') {
      throw StateError("This account couldn't be approved. Check you're signed in as an admin.");
    }
    String? warning;
    if (p.userType == 'operator') {
      final rows = await supabase.from('agency_listings').update({'status': 'active'}).eq('profile_id', p.id).select('id');
      if ((rows as List).isEmpty) warning = "Approved, but their operator page couldn't be made public.";
    } else if (p.userType == 'guide') {
      final rows = await supabase.from('guide_listings').update({'status': 'active'}).eq('user_id', p.id).select('id');
      if ((rows as List).isEmpty) warning = "Approved, but their guide page couldn't be made public.";
    }
    await _notify(p.id, 'You are verified!',
        'Your identity verification has been approved. Your account is now fully active.', 'success');
    return warning;
  }

  Future<void> rejectPerson(PendingPerson p, String reason) async {
    final partner = p.userType == 'guide' || p.userType == 'operator';
    final updated = await supabase
        .from('profiles')
        .update({
          'verification_status': 'rejected',
          'verification_rejection_reason': reason,
          'verification_reviewed_at': DateTime.now().toUtc().toIso8601String(),
          'verification_reviewed_by': _uid,
          if (partner) 'status': 'rejected',
        })
        .eq('id', p.id)
        .select('verification_status');
    if ((updated as List).isEmpty || updated.first['verification_status'] != 'rejected') {
      throw StateError("This account couldn't be updated. Check you're signed in as an admin.");
    }
    if (p.userType == 'operator') {
      await supabase.from('agency_listings').update({'status': 'rejected'}).eq('profile_id', p.id);
    } else if (p.userType == 'guide') {
      await supabase.from('guide_listings').update({'status': 'rejected'}).eq('user_id', p.id);
    }
    await _notify(p.id, 'Verification update', 'Your document was not approved. Reason: $reason', 'warning');
  }

  // ── Packages operators sent for review ─────────────────────────────────────

  Future<List<PendingPackage>> fetchPendingPackages() async {
    final rows = await supabase
        .from('itineraries')
        .select('id, title, created_by, duration_days, indicative_price, cover_photo_url, created_at')
        .eq('status', 'pending_review')
        .order('created_at', ascending: true);
    final names = await _names(rows.map((r) => r['created_by']).whereType<String>());
    return rows
        .map((r) => PendingPackage(
              id: r['id'] as String,
              title: _str(r['title']) ?? 'Untitled package',
              operatorId: r['created_by'] as String?,
              operatorName: names[r['created_by']],
              durationDays: (r['duration_days'] as num?)?.toInt(),
              price: _str(r['indicative_price']),
              coverUrl: _str(r['cover_photo_url']),
              createdAt: _date(r['created_at']),
            ))
        .toList();
  }

  /// Publish (goes live) or send back to draft for changes.
  Future<void> decidePackage(PendingPackage p, {required bool publish}) async {
    final status = publish ? 'published' : 'draft';
    final rows = await supabase.from('itineraries').update({'status': status}).eq('id', p.id).select('id');
    if ((rows as List).isEmpty) throw StateError("This package couldn't be updated. It may have been changed already.");
    if (p.operatorId != null) {
      await _notify(
        p.operatorId!,
        publish ? 'Itinerary published!' : 'Itinerary sent back for changes',
        publish
            ? 'Your itinerary "${p.title}" is now live and bookable.'
            : 'Your itinerary "${p.title}" was sent back to draft. Update it and resubmit for review.',
        publish ? 'success' : 'info',
      );
    }
  }

  // ── Operators asking to run our itineraries ────────────────────────────────

  Future<List<PendingApplication>> fetchPendingApplications() async {
    final rows = await supabase
        .from('itinerary_operators')
        .select('id, itinerary_id, operator_id, applied_at, itineraries(title)')
        .eq('status', 'pending')
        .order('applied_at', ascending: true);
    final names = await _names(rows.map((r) => r['operator_id']).whereType<String>());
    return rows
        .map((r) => PendingApplication(
              id: r['id'] as String,
              operatorId: r['operator_id'] as String,
              operatorName: names[r['operator_id']] ?? 'An operator',
              itineraryTitle: _embeddedName(r['itineraries'], 'title') ?? 'an itinerary',
              itineraryId: r['itinerary_id'] as String?,
              appliedAt: _date(r['applied_at']),
            ))
        .toList();
  }

  Future<void> decideApplication(PendingApplication a, {required bool approve}) async {
    final status = approve ? 'approved' : 'rejected';
    final rows = await supabase
        .from('itinerary_operators')
        .update({'status': status, 'approved_at': approve ? DateTime.now().toUtc().toIso8601String() : null})
        .eq('id', a.id)
        .select('id');
    if ((rows as List).isEmpty) throw StateError("This application couldn't be updated.");
    await _notify(
      a.operatorId,
      approve ? 'Application approved!' : 'Application update',
      approve
          ? 'You\'re now approved to fulfill "${a.itineraryTitle}". It will appear as bookable on your profile.'
          : 'Your application to fulfill "${a.itineraryTitle}" wasn\'t approved this time.',
      approve ? 'success' : 'info',
    );
  }

  // ── Trip requests from travellers ──────────────────────────────────────────

  Future<List<TripRequest>> fetchOpenRequests() async {
    final rows = await supabase
        .from('itinerary_requests')
        .select('*, profiles(full_name), itineraries!itinerary_id(title)')
        .inFilter('status', ['pending', 'in_progress'])
        .order('created_at', ascending: true);
    return rows.map(TripRequest.fromJson).toList();
  }

  Future<void> declineRequest(TripRequest r) async {
    final rows = await supabase
        .from('itinerary_requests')
        .update({'status': 'declined', 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', r.id)
        .select('id');
    if ((rows as List).isEmpty) throw StateError("This request couldn't be updated.");
    await _notify(
      r.touristId,
      'Update on your itinerary request',
      "We weren't able to put together a package for your request this time. Feel free to try again with different details.",
      'info',
    );
  }

  /// Verified operators the admin can hand a request to.
  Future<List<OperatorChoice>> fetchVerifiedOperators() async {
    final rows = await supabase.rpc('get_verified_operators') as List;
    return rows
        .map((r) => OperatorChoice(id: r['id'] as String, name: _str(r['full_name']) ?? 'Operator'))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  /// Hands the request to an operator: creates the booking (for the trip,
  /// or a direct booking for a "plan my trip" request), closes the request
  /// and notifies both sides. Returns the operator's name.
  Future<String> assignOperator(
    TripRequest r, {
    required String operatorId,
    required DateTime start,
    DateTime? end,
    required int people,
    String? note,
  }) async {
    String day(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    try {
      final res = await supabase.rpc('admin_assign_operator', params: {
        'p_request_id': r.id,
        'p_operator_id': operatorId,
        'p_start_date': day(start),
        'p_end_date': end == null ? null : day(end),
        'p_people': people,
        'p_note': (note == null || note.trim().isEmpty) ? null : note.trim(),
      });
      return (res is Map ? res['operator'] as String? : null) ?? 'the operator';
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') {
        throw StateError("Assigning operators isn't switched on yet. Run the latest SQL (RUN_THIS_16) in Supabase.");
      }
      throw StateError(e.message);
    }
  }

  /// Marks a request as being worked on, so it's clear someone has it.
  Future<void> markInProgress(TripRequest r) async {
    await supabase
        .from('itinerary_requests')
        .update({'status': 'in_progress', 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', r.id);
  }

  // ── Feedback and contact form ──────────────────────────────────────────────

  Future<List<FeedbackItem>> fetchFeedback() async {
    final rows = await supabase.from('feedback').select().order('created_at', ascending: false).limit(50);
    return rows.map(FeedbackItem.fromJson).toList();
  }

  Future<List<ContactMessage>> fetchContactMessages() async {
    final rows = await supabase.from('contact_messages').select().order('created_at', ascending: false).limit(50);
    return rows.map(ContactMessage.fromJson).toList();
  }
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) => AdminRepository());

final pendingPeopleProvider =
    FutureProvider.autoDispose<List<PendingPerson>>((ref) => ref.watch(adminRepositoryProvider).fetchPendingPeople());
final pendingPackagesProvider =
    FutureProvider.autoDispose<List<PendingPackage>>((ref) => ref.watch(adminRepositoryProvider).fetchPendingPackages());
final pendingApplicationsProvider = FutureProvider.autoDispose<List<PendingApplication>>(
    (ref) => ref.watch(adminRepositoryProvider).fetchPendingApplications());
final openRequestsProvider =
    FutureProvider.autoDispose<List<TripRequest>>((ref) => ref.watch(adminRepositoryProvider).fetchOpenRequests());
final verifiedOperatorsProvider = FutureProvider.autoDispose<List<OperatorChoice>>(
    (ref) => ref.watch(adminRepositoryProvider).fetchVerifiedOperators());
final adminFeedbackProvider =
    FutureProvider.autoDispose<List<FeedbackItem>>((ref) => ref.watch(adminRepositoryProvider).fetchFeedback());
final adminContactProvider =
    FutureProvider.autoDispose<List<ContactMessage>>((ref) => ref.watch(adminRepositoryProvider).fetchContactMessages());

/// Reloads every admin list (after an action, or pull to refresh).
void refreshAdmin(WidgetRef ref) {
  ref.invalidate(pendingPeopleProvider);
  ref.invalidate(pendingPackagesProvider);
  ref.invalidate(pendingApplicationsProvider);
  ref.invalidate(openRequestsProvider);
  ref.invalidate(adminFeedbackProvider);
  ref.invalidate(adminContactProvider);
}
