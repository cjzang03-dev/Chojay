/// The signed-in user's own `profiles` row — enough to decide which shell
/// to route into (tourist vs. partner) and to show approval status.
class Profile {
  const Profile({
    required this.id,
    required this.userType,
    this.fullName,
    this.email,
    this.status,
    this.verificationStatus,
    this.phone,
    this.country,
    this.bio,
    this.photoUrl,
    this.isAdmin = false,
    this.hasIdDocument = false,
    this.rejectionReason,
    this.agencyCode,
  });

  final String id;
  final String userType; // tourist / guide / operator / local / local_business
  final String? fullName;
  final String? email;
  final String? status; // active / pending (guides/operators until approved)
  final String? verificationStatus; // pending / approved / rejected
  final String? phone;
  final String? country;
  final String? bio;
  final String? photoUrl;
  final bool isAdmin;

  /// A passport/ID (travellers) or licence (partners) has been uploaded.
  final bool hasIdDocument;
  final String? rejectionReason;

  /// Operators: the code guides enter to join their team.
  final String? agencyCode;

  bool get isPartner => userType == 'guide' || userType == 'operator';

  /// What to show under the name: the account's role, in plain words.
  String get roleLabel {
    if (isAdmin) return 'Admin';
    return switch (userType) {
      'operator' => 'Tour operator',
      'guide' => 'Guide',
      'local_business' || 'local' => 'Local business',
      _ => 'Traveller',
    };
  }

  factory Profile.fromJson(Map<String, dynamic> json) {
    return Profile(
      id: json['id'] as String,
      userType: json['user_type'] as String? ?? 'tourist',
      fullName: json['full_name'] as String?,
      email: json['email'] as String?,
      status: json['status'] as String?,
      verificationStatus: json['verification_status'] as String?,
      phone: json['phone'] as String?,
      country: json['country'] as String?,
      bio: json['bio'] as String?,
      photoUrl: json['photo_url'] as String?,
      isAdmin: json['is_admin'] as bool? ?? false,
      hasIdDocument:
          (json['verification_document_path'] as String?)?.isNotEmpty ?? false,
      rejectionReason: json['verification_rejection_reason'] as String?,
      agencyCode: json['agency_code'] as String?,
    );
  }
}
