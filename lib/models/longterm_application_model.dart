class LongTermApplicationModel {
  final int id;
  final String userId;
  final String applicationType;
  final String? controlNumber;

  final String lastName;
  final String firstName;
  final String srCode;
  final String gender;
  final String phoneNumber;
  final DateTime dateOfBirth;
  final String presentAddress;

  final double? distanceFromCampus;
  final double? monthlyFamilyIncome;

  final String? eSignatureUrl;
  final String? applicationPdfUrl;
  final String status;

  // ── HRMO / OSD (replaces SDO) ──
  final String? hrmoOsdSignatureUrl;
  final String? hrmoOsdSignatoryName;
  final DateTime? hrmoOsdApprovalDate;

  // ── VICE ──
  final String? viceSignatureUrl;
  final String? viceSignatoryName;
  final DateTime? viceApprovalDate;

  final int? rank;
  final double? weightedScore;
  final DateTime? releasedAt;
  final String? releasedBy;

  final String? gsoOfficerName;
  final String? gsoSignatureUrl;
  final String? gsoReleaseRemarks;
  final int? assignedBikeId;
  final String? assignedBikeNumber;

  // ── MEDICAL ──
  final String? physicianName;
  final String? physicianLicenseNumber;
  final String? physicianSignatureUrl;
  final DateTime? examinationDate;
  final String? medicalRemarks;
  final bool? isFitToUseBike;

  // ── REASSESSMENT ──
  final bool? reassessmentRequested;
  final DateTime? reassessmentRequestDate;
  final bool? reassessmentApproved;
  final String? reassessmentReviewedBy;
  final DateTime? reassessmentReviewedAt;
  final String? reassessmentRemarks;

  final int? medicalAppointmentId;
  final String? medicalStatus;

  final String? adminNotes;
  final String? rejectionReason;
  final DateTime? reviewedAt;

  final String? finalApplicantSignatureUrl;

  final DateTime? semesterStart;
  final DateTime? semesterEnd;

  final DateTime createdAt;
  final DateTime updatedAt;

  LongTermApplicationModel({
    required this.id,
    required this.userId,
    this.applicationType = 'semestral',
    this.controlNumber,
    required this.lastName,
    required this.firstName,
    required this.srCode,
    required this.gender,
    required this.phoneNumber,
    required this.dateOfBirth,
    required this.presentAddress,
    this.distanceFromCampus,
    this.monthlyFamilyIncome,
    this.eSignatureUrl,
    this.applicationPdfUrl,
    this.finalApplicantSignatureUrl,
    required this.status,

    this.hrmoOsdSignatureUrl,
    this.hrmoOsdSignatoryName,
    this.hrmoOsdApprovalDate,

    this.viceSignatureUrl,
    this.viceSignatoryName,
    this.viceApprovalDate,

    this.rank,
    this.weightedScore,
    this.releasedAt,
    this.releasedBy,
    this.gsoOfficerName,
    this.gsoSignatureUrl,
    this.gsoReleaseRemarks,
    this.assignedBikeId,
    this.assignedBikeNumber,

    this.physicianName,
    this.physicianLicenseNumber,
    this.physicianSignatureUrl,
    this.examinationDate,
    this.medicalRemarks,
    this.isFitToUseBike,

    this.reassessmentRequested,
    this.reassessmentRequestDate,
    this.reassessmentApproved,
    this.reassessmentReviewedBy,
    this.reassessmentReviewedAt,
    this.reassessmentRemarks,

    this.medicalAppointmentId,
    this.medicalStatus,
    this.adminNotes,
    this.rejectionReason,
    this.reviewedAt,

    this.semesterStart,
    this.semesterEnd,

    required this.createdAt,
    required this.updatedAt,
  });

  factory LongTermApplicationModel.fromJson(Map<String, dynamic> json) {
    return LongTermApplicationModel(
      id: json['id'],
      userId: json['user_id'],
      applicationType: json['application_type'] ?? 'semestral',
      controlNumber: json['control_number'],

      lastName: json['last_name'],
      firstName: json['first_name'],
      srCode: json['sr_code'],
      gender: json['gender'],
      phoneNumber: json['phone_number'],
      dateOfBirth: DateTime.parse(json['date_of_birth']),
      presentAddress: json['present_address'],

      distanceFromCampus: json['distance_from_campus'] != null
          ? (json['distance_from_campus'] as num).toDouble()
          : null,

      monthlyFamilyIncome: json['monthly_family_income'] != null
          ? (json['monthly_family_income'] as num).toDouble()
          : null,

      eSignatureUrl: json['e_signature_url'],
      applicationPdfUrl: json['application_pdf_url'],
      status: json['status'],

      // ✅ HRMO / OSD
      hrmoOsdSignatureUrl: json['hrmo_osd_signature_url'],
      hrmoOsdSignatoryName: json['hrmo_osd_signatory_name'],
      hrmoOsdApprovalDate: json['hrmo_osd_approval_date'] != null
          ? DateTime.parse(json['hrmo_osd_approval_date'])
          : null,

      // ✅ VICE
      viceSignatureUrl: json['vice_signature_url'],
      viceSignatoryName: json['vice_signatory_name'],
      viceApprovalDate: json['vice_approval_date'] != null
          ? DateTime.parse(json['vice_approval_date'])
          : null,

      rank: json['rank'],
      weightedScore: json['weighted_score'] != null
          ? (json['weighted_score'] as num).toDouble()
          : null,

      releasedAt: json['released_at'] != null
          ? DateTime.parse(json['released_at'])
          : null,

      finalApplicantSignatureUrl: json['final_applicant_signature_url'],

      releasedBy: json['released_by'],
      gsoOfficerName: json['gso_officer_name'],
      gsoSignatureUrl: json['gso_signature_url'],
      gsoReleaseRemarks: json['gso_release_remarks'],
      assignedBikeId: json['assigned_bike_id'],
      assignedBikeNumber: json['assigned_bike_number'],

      physicianName: json['physician_name'],
      physicianLicenseNumber: json['physician_license_number'],
      physicianSignatureUrl: json['physician_signature_url'],
      examinationDate: json['examination_date'] != null
          ? DateTime.parse(json['examination_date'])
          : null,
      medicalRemarks: json['medical_remarks'],
      isFitToUseBike: json['is_fit_to_use_bike'],

      reassessmentRequested: json['reassessment_requested'],
      reassessmentRequestDate: json['reassessment_request_date'] != null
          ? DateTime.parse(json['reassessment_request_date'])
          : null,
      reassessmentApproved: json['reassessment_approved'],
      reassessmentReviewedBy: json['reassessment_reviewed_by'],
      reassessmentReviewedAt: json['reassessment_reviewed_at'] != null
          ? DateTime.parse(json['reassessment_reviewed_at'])
          : null,
      reassessmentRemarks: json['reassessment_remarks'],

      medicalAppointmentId: json['medical_appointment_id'],
      medicalStatus: json['medical_status'],
      adminNotes: json['admin_notes'],
      rejectionReason: json['rejection_reason'],

      reviewedAt: json['reviewed_at'] != null
          ? DateTime.parse(json['reviewed_at'])
          : null,

      semesterStart: json['semester_start'] != null
          ? DateTime.parse(json['semester_start'])
          : null,
      semesterEnd: json['semester_end'] != null
          ? DateTime.parse(json['semester_end'])
          : null,

      createdAt: DateTime.parse(json['created_at']),
      updatedAt: DateTime.parse(json['updated_at']),
    );
  }
}
